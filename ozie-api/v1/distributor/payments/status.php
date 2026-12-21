<?php
if (!defined('OZIE_API')) fail('Direct access is not permitted.', 403);
require_once __DIR__ . '/../../../core/distributor_order_helpers.php';
[$db, $user, $userId, $dist] = ozie_dist_order_context();
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'GET') fail('Method not allowed.', 405);
$orderId = (int)($_GET['order_id'] ?? 0);
if ($orderId <= 0) fail('A valid order_id query parameter is required.', 422);
$stmt = $db->prepare('SELECT id, order_number, total_amount, payment_method, payment_status, order_status, invoice_number, created_at FROM manufacturer_orders WHERE id = ? AND distributor_id = ? LIMIT 1');
$stmt->bind_param('ii', $orderId, $userId);
$stmt->execute();
$order = $stmt->get_result()->fetch_assoc();
$stmt->close();
if (!$order) fail('Order was not found for this distributor.', 404);
$tx = $db->prepare('SELECT gateway, gateway_order_id, gateway_payment_id, amount_paise, currency, status, refund_id, failure_reason, created_at, paid_at FROM distributor_payment_transactions WHERE order_id = ? AND distributor_user_id = ? ORDER BY id DESC LIMIT 1');
$tx->bind_param('ii', $orderId, $userId);
$tx->execute();
$payment = $tx->get_result()->fetch_assoc();
$tx->close();
if ($payment) {
    $payment['amount_paise'] = (int)$payment['amount_paise'];
}
ok([
    'order' => [
        'order_id' => (int)$order['id'],
        'order_number' => (string)$order['order_number'],
        'total_amount' => (float)$order['total_amount'],
        'order_status' => (string)$order['order_status'],
        'payment_status' => (string)$order['payment_status'],
        'invoice_number' => $order['invoice_number'],
        'created_at' => $order['created_at'],
    ],
    'payment' => $payment,
], 'Distributor order payment status loaded successfully.');
