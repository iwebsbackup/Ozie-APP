<?php
if (!defined('OZIE_API')) fail('Direct access is not permitted.', 403);
require_once __DIR__ . '/../../../core/distributor_order_helpers.php';
require_once __DIR__ . '/../../../core/razorpay_gateway.php';
[$db, $user, $userId, $dist] = ozie_dist_order_context();
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'POST') fail('Method not allowed.', 405);
$body = json_body();
$orderId = (int)($body['order_id'] ?? 0);
$gatewayOrderId = trim((string)($body['razorpay_order_id'] ?? ''));
$paymentId = trim((string)($body['razorpay_payment_id'] ?? ''));
$signature = trim((string)($body['razorpay_signature'] ?? ''));
if ($orderId <= 0 || $gatewayOrderId === '' || $paymentId === '' || $signature === '') {
    fail('order_id, razorpay_order_id, razorpay_payment_id and razorpay_signature are required.', 422);
}
if (!ozie_razorpay_verify_signature($gatewayOrderId, $paymentId, $signature)) {
    fail('Payment signature verification failed.', 401, ['payment' => 'invalid_signature']);
}

$lookup = $db->prepare("SELECT t.id AS transaction_id, t.amount_paise, t.currency, t.status AS transaction_status, o.id AS order_id, o.order_number, o.total_amount, o.payment_status FROM distributor_payment_transactions t INNER JOIN manufacturer_orders o ON o.id = t.order_id WHERE t.order_id = ? AND t.distributor_user_id = ? AND t.gateway_order_id = ? AND o.distributor_id = ? LIMIT 1");
$lookup->bind_param('iisi', $orderId, $userId, $gatewayOrderId, $userId);
$lookup->execute();
$record = $lookup->get_result()->fetch_assoc();
$lookup->close();
if (!$record) fail('Payment attempt was not found for this distributor order.', 404);
if ((string)$record['transaction_status'] === 'verified') {
    ok(['order_id' => $orderId, 'order_number' => (string)$record['order_number'], 'payment_status' => 'Paid', 'order_status' => 'Approved', 'invoice_number' => (string)$record['order_number'], 'already_verified' => true], 'Payment was already verified.');
}

$payment = ozie_razorpay_request('GET', 'payments/' . rawurlencode($paymentId));
$expectedAmount = (int)$record['amount_paise'];
if ((string)($payment['order_id'] ?? '') !== $gatewayOrderId || (int)($payment['amount'] ?? 0) !== $expectedAmount || strtoupper((string)($payment['currency'] ?? '')) !== strtoupper((string)$record['currency'])) {
    fail('Payment details do not match this order.', 422, ['payment' => 'amount_or_order_mismatch']);
}

if ((string)($payment['status'] ?? '') === 'authorized') {
    $captured = ozie_razorpay_request('POST', 'payments/' . rawurlencode($paymentId) . '/capture', [
        'amount' => $expectedAmount,
        'currency' => (string)$record['currency'],
    ]);
    $payment = $captured;
}
if ((string)($payment['status'] ?? '') !== 'captured') {
    fail('Payment is not captured yet. Do not retry checkout; check payment status or retry payment.', 409, [
        'gateway_payment_status' => (string)($payment['status'] ?? 'unknown'),
    ]);
}

$itemsStmt = $db->prepare('SELECT product_id, product_name, quantity, price, subtotal FROM manufacturer_order_items WHERE order_id = ? ORDER BY id ASC');
$itemsStmt->bind_param('i', $orderId);
$itemsStmt->execute();
$itemsRes = $itemsStmt->get_result();
$orderItems = [];
while ($r = $itemsRes->fetch_assoc()) $orderItems[] = $r;
$itemsStmt->close();
if (!$orderItems) fail('Order has no saved items. Contact support before retrying payment.', 409);

$stockProblem = null;
try {
    $db->begin_transaction();
    $lock = $db->prepare('SELECT id, order_number, total_amount, payment_status, order_status FROM manufacturer_orders WHERE id = ? AND distributor_id = ? LIMIT 1 FOR UPDATE');
    $lock->bind_param('ii', $orderId, $userId);
    $lock->execute();
    $lockedOrder = $lock->get_result()->fetch_assoc();
    $lock->close();
    if (!$lockedOrder) throw new DomainException('Order not found.', 404);
    if (strtolower((string)$lockedOrder['payment_status']) === 'paid') {
        $db->commit();
        ok(['order_id' => $orderId, 'order_number' => (string)$lockedOrder['order_number'], 'payment_status' => 'Paid', 'order_status' => 'Approved', 'invoice_number' => (string)$lockedOrder['order_number'], 'already_verified' => true], 'Payment was already verified.');
    }

    $txLock = $db->prepare('SELECT id, status FROM distributor_payment_transactions WHERE id = ? AND order_id = ? AND distributor_user_id = ? FOR UPDATE');
    $txId = (int)$record['transaction_id'];
    $txLock->bind_param('iii', $txId, $orderId, $userId);
    $txLock->execute();
    $tx = $txLock->get_result()->fetch_assoc();
    $txLock->close();
    if (!$tx) throw new DomainException('Payment attempt not found.', 404);
    if ((string)$tx['status'] === 'verified') {
        $db->commit();
        ok(['order_id' => $orderId, 'order_number' => (string)$lockedOrder['order_number'], 'payment_status' => 'Paid', 'order_status' => 'Approved', 'invoice_number' => (string)$lockedOrder['order_number'], 'already_verified' => true], 'Payment was already verified.');
    }

    // Lock and validate all product stock before deducting any stock.
    $productLock = $db->prepare('SELECT id, name, stock, availability_status FROM manufacturer_inventory WHERE id = ? LIMIT 1 FOR UPDATE');
    foreach ($orderItems as $item) {
        $pid = (int)$item['product_id'];
        $qty = (int)$item['quantity'];
        $productLock->bind_param('i', $pid);
        $productLock->execute();
        $product = $productLock->get_result()->fetch_assoc();
        if (!$product) { $stockProblem = 'Product ID ' . $pid . ' is no longer available.'; break; }
        if (strtolower(trim((string)($product['availability_status'] ?? 'available'))) !== 'available' || (int)$product['stock'] < $qty) {
            $stockProblem = (string)$product['name'] . ' does not have enough stock after payment.';
            break;
        }
    }
    $productLock->close();
    if ($stockProblem !== null) {
        $db->rollback();
    } else {
        $deduct = $db->prepare("UPDATE manufacturer_inventory SET stock = stock - ? WHERE id = ? AND stock >= ? AND LOWER(COALESCE(availability_status,'available')) = 'available'");
        foreach ($orderItems as $item) {
            $pid = (int)$item['product_id'];
            $qty = (int)$item['quantity'];
            $deduct->bind_param('iii', $qty, $pid, $qty);
            $deduct->execute();
            if ($deduct->affected_rows !== 1) throw new RuntimeException('Stock changed during payment confirmation.');
        }
        $deduct->close();

        $updateOrder = $db->prepare("UPDATE manufacturer_orders SET payment_status = 'Paid', order_status = 'Approved', payment_method = 'Online (Razorpay)', invoice_number = order_number WHERE id = ? AND distributor_id = ?");
        $updateOrder->bind_param('ii', $orderId, $userId);
        $updateOrder->execute();
        $updateOrder->close();

        $updateTx = $db->prepare("UPDATE distributor_payment_transactions SET gateway_payment_id = ?, status = 'verified', signature_verified = 1, paid_at = NOW(), updated_at = NOW() WHERE id = ? AND order_id = ? AND distributor_user_id = ?");
        $updateTx->bind_param('siii', $paymentId, $txId, $orderId, $userId);
        $updateTx->execute();
        $updateTx->close();

        // Clear the cart only if it still exactly matches the lines paid for; never erase later edits.
        $cartStmt = $db->prepare('SELECT product_id, SUM(product_quantity) AS quantity FROM distributor_cart WHERE user_id = ? GROUP BY product_id');
        $cartStmt->bind_param('i', $userId);
        $cartStmt->execute();
        $cartRows = $cartStmt->get_result()->fetch_all(MYSQLI_ASSOC);
        $cartStmt->close();
        $cartMap = [];
        foreach ($cartRows as $cr) $cartMap[(int)$cr['product_id']] = (int)$cr['quantity'];
        $orderMap = [];
        foreach ($orderItems as $oi) $orderMap[(int)$oi['product_id']] = ($orderMap[(int)$oi['product_id']] ?? 0) + (int)$oi['quantity'];
        ksort($cartMap); ksort($orderMap);
        if ($cartMap === $orderMap) {
            $clearCart = $db->prepare('DELETE FROM distributor_cart WHERE user_id = ?');
            $clearCart->bind_param('i', $userId);
            $clearCart->execute();
            $clearCart->close();
            $cartCleared = true;
        } else {
            $cartCleared = false;
        }

        // Notify manufacturer only once the gateway payment is verified.
        try {
            $manufacturers = $db->query("SELECT id FROM users WHERE LOWER(user_type) = 'manufacturer'");
            if ($manufacturers instanceof mysqli_result) {
                $notice = $db->prepare("INSERT INTO notifications (user_id, type, message, related_id, is_read, created_at) VALUES (?, 'manufacturer', ?, ?, 0, NOW())");
                $message = 'New paid distributor order #' . (string)$lockedOrder['order_number'] . ' has been confirmed.';
                while ($m = $manufacturers->fetch_assoc()) {
                    $manufacturerUserId = (int)$m['id'];
                    $notice->bind_param('isi', $manufacturerUserId, $message, $orderId);
                    $notice->execute();
                }
                $notice->close();
                $manufacturers->free();
            }
        } catch (Throwable $notificationError) {
            error_log('[ozie-api distributor payment] notification failed: ' . $notificationError->getMessage());
        }
        $db->commit();
    }
} catch (Throwable $e) {
    try { $db->rollback(); } catch (Throwable $ignored) {}
    error_log('[ozie-api distributor payment verify] ' . get_class($e) . ': ' . $e->getMessage());
    fail($e instanceof DomainException ? $e->getMessage() : 'Unable to finalize the paid order. Contact support before retrying.', $e instanceof DomainException ? max(400, (int)$e->getCode()) : 500);
}

if ($stockProblem !== null) {
    // The gateway has captured funds but stock changed during checkout. Attempt an immediate refund.
    $refundStatus = 'refund_pending';
    $refundId = null;
    try {
        $refund = ozie_razorpay_request('POST', 'payments/' . rawurlencode($paymentId) . '/refund', [
            'amount' => $expectedAmount,
            'notes' => ['internal_order_id' => (string)$orderId, 'reason' => 'Stock unavailable after payment'],
        ]);
        $refundId = (string)($refund['id'] ?? '');
        $refundStatus = $refundId !== '' ? 'refund_initiated' : 'refund_pending';
    } catch (Throwable $refundError) {
        error_log('[ozie-api distributor payment] automatic refund failed for order ' . $orderId . ': ' . $refundError->getMessage());
    }
    $safeRefundStatus = $refundStatus;
    $safePaymentId = $paymentId;
    $upTx = $db->prepare('UPDATE distributor_payment_transactions SET gateway_payment_id = ?, status = ?, refund_id = ?, updated_at = NOW() WHERE id = ?');
    $upTx->bind_param('sssi', $safePaymentId, $safeRefundStatus, $refundId, $txId);
    $upTx->execute();
    $upTx->close();
    $newPaymentStatus = $refundStatus === 'refund_initiated' ? 'Refunded' : 'Refund Pending';
    $newOrderStatus = $refundStatus === 'refund_initiated' ? 'Cancelled' : 'Payment Review';
    $upOrder = $db->prepare('UPDATE manufacturer_orders SET payment_status = ?, order_status = ? WHERE id = ? AND distributor_id = ?');
    $upOrder->bind_param('ssii', $newPaymentStatus, $newOrderStatus, $orderId, $userId);
    $upOrder->execute();
    $upOrder->close();
    fail('Payment was captured but stock became unavailable. The order was not approved; refund status: ' . $refundStatus . '.', 409, [
        'order_id' => $orderId,
        'refund_id' => $refundId,
        'refund_status' => $refundStatus,
        'reason' => $stockProblem,
    ]);
}

ok([
    'order_id' => $orderId,
    'order_number' => (string)$record['order_number'],
    'invoice_number' => (string)$record['order_number'],
    'invoice_available' => true,
    'payment_status' => 'Paid',
    'order_status' => 'Approved',
    'razorpay_payment_id' => $paymentId,
    'cart_cleared' => $cartCleared ?? false,
], 'Payment verified and distributor order approved.');
