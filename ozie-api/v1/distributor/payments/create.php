<?php
if (!defined('OZIE_API')) fail('Direct access is not permitted.', 403);
require_once __DIR__ . '/../../../core/distributor_order_helpers.php';
require_once __DIR__ . '/../../../core/razorpay_gateway.php';
[$db, $user, $userId, $dist] = ozie_dist_order_context();
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'POST') fail('Method not allowed.', 405);
$body = json_body();
$orderId = (int)($body['order_id'] ?? 0);
if ($orderId <= 0) fail('A valid order_id is required.', 422, ['order_id' => 'Required.']);

$cfg = ozie_razorpay_config();
$stmt = $db->prepare('SELECT id, order_number, total_amount, payment_status, order_status FROM manufacturer_orders WHERE id = ? AND distributor_id = ? LIMIT 1');
$stmt->bind_param('ii', $orderId, $userId);
$stmt->execute();
$order = $stmt->get_result()->fetch_assoc();
$stmt->close();
if (!$order) fail('Order was not found for this distributor.', 404);
if (strtolower((string)$order['payment_status']) === 'paid') fail('This order is already paid.', 409);
if (!in_array(strtolower((string)$order['order_status']), ['pending', 'payment failed', 'failed'], true)) {
    fail('This order is not eligible for online payment.', 409, ['order_status' => $order['order_status']]);
}
$amountPaise = (int)round(((float)$order['total_amount']) * 100);
if ($amountPaise <= 0) fail('Order amount must be greater than zero.', 422);

// Reuse a recent, still-open Razorpay order to prevent duplicate gateway orders on button re-taps.
$existing = $db->prepare("SELECT gateway_order_id, amount_paise, currency FROM distributor_payment_transactions WHERE order_id = ? AND distributor_user_id = ? AND status = 'created' AND created_at >= DATE_SUB(NOW(), INTERVAL 15 MINUTE) ORDER BY id DESC LIMIT 1");
$existing->bind_param('ii', $orderId, $userId);
$existing->execute();
$attempt = $existing->get_result()->fetch_assoc();
$existing->close();

if ($attempt && (int)$attempt['amount_paise'] === $amountPaise && strtoupper((string)$attempt['currency']) === $cfg['currency']) {
    $gatewayOrderId = (string)$attempt['gateway_order_id'];
} else {
    $gateway = ozie_razorpay_request('POST', 'orders', [
        'amount' => $amountPaise,
        'currency' => $cfg['currency'],
        'receipt' => substr((string)$order['order_number'], 0, 40),
        'notes' => [
            'internal_order_id' => (string)$orderId,
            'distributor_user_id' => (string)$userId,
        ],
    ]);
    $gatewayOrderId = trim((string)($gateway['id'] ?? ''));
    if ($gatewayOrderId === '' || (int)($gateway['amount'] ?? 0) !== $amountPaise || strtoupper((string)($gateway['currency'] ?? '')) !== $cfg['currency']) {
        error_log('[ozie-api razorpay create] Gateway order response did not match requested amount/currency.');
        fail('Payment gateway did not return a valid payment order.', 502);
    }
    $ins = $db->prepare("INSERT INTO distributor_payment_transactions (order_id, distributor_user_id, gateway, gateway_order_id, amount_paise, currency, status, created_at, updated_at) VALUES (?, ?, 'razorpay', ?, ?, ?, 'created', NOW(), NOW())");
    $ins->bind_param('iisis', $orderId, $userId, $gatewayOrderId, $amountPaise, $cfg['currency']);
    $ins->execute();
    $ins->close();
}

// A retry after a failed attempt is allowed; the order itself remains the same.
$pending = $db->prepare("UPDATE manufacturer_orders SET payment_status = 'Pending', order_status = 'Pending', payment_method = 'Online' WHERE id = ? AND distributor_id = ? AND LOWER(payment_status) <> 'paid'");
$pending->bind_param('ii', $orderId, $userId);
$pending->execute();
$pending->close();

ok([
    'order_id' => $orderId,
    'order_number' => (string)$order['order_number'],
    'razorpay' => [
        'key_id' => $cfg['key_id'],
        'order_id' => $gatewayOrderId,
        'amount' => $amountPaise,
        'currency' => $cfg['currency'],
        'name' => 'Orderezee',
        'description' => 'Distributor purchase order ' . (string)$order['order_number'],
        'prefill' => [
            'name' => (string)($dist['name'] ?? $user['name'] ?? ''),
            'email' => (string)($dist['email'] ?? $user['email'] ?? ''),
            'contact' => (string)($dist['mobile'] ?? $user['mobile'] ?? ''),
        ],
        'theme' => ['color' => '#1677FF'],
    ],
    'payment_verify_api' => '/ozie-api/index.php?route=v1/distributor/payments/verify',
    'payment_failure_api' => '/ozie-api/index.php?route=v1/distributor/payments/failure',
], 'Razorpay payment order created successfully.', 201);
