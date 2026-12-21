<?php
if (!defined('OZIE_API')) fail('Direct access is not permitted.', 403);
require_once __DIR__ . '/../../../core/distributor_order_helpers.php';
[$db, $user, $userId, $dist] = ozie_dist_order_context();
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'POST') fail('Method not allowed.', 405);
$body = json_body();
$orderId = (int)($body['order_id'] ?? 0);
$gatewayOrderId = trim((string)($body['razorpay_order_id'] ?? ''));
$reason = trim((string)($body['reason'] ?? 'Payment was cancelled or failed by the user.'));
if ($orderId <= 0 || $gatewayOrderId === '') fail('order_id and razorpay_order_id are required.', 422);
if (strlen($reason) > 500) $reason = substr($reason, 0, 500);

$check = $db->prepare('SELECT id FROM manufacturer_orders WHERE id = ? AND distributor_id = ? LIMIT 1');
$check->bind_param('ii', $orderId, $userId);
$check->execute();
$found = $check->get_result()->fetch_assoc();
$check->close();
if (!$found) fail('Order was not found for this distributor.', 404);

$tx = $db->prepare("UPDATE distributor_payment_transactions SET status = 'failed', failure_reason = ?, updated_at = NOW() WHERE order_id = ? AND distributor_user_id = ? AND gateway_order_id = ? AND status = 'created'");
$tx->bind_param('siis', $reason, $orderId, $userId, $gatewayOrderId);
$tx->execute();
$changed = $tx->affected_rows;
$tx->close();

$up = $db->prepare("UPDATE manufacturer_orders SET payment_status = 'Failed', order_status = 'Payment Failed' WHERE id = ? AND distributor_id = ? AND LOWER(payment_status) <> 'paid'");
$up->bind_param('ii', $orderId, $userId);
$up->execute();
$up->close();

ok([
    'order_id' => $orderId,
    'payment_status' => 'Failed',
    'order_status' => 'Payment Failed',
    'cart_retained' => true,
    'attempt_updated' => $changed > 0,
    'retry_payment_api' => '/ozie-api/index.php?route=v1/distributor/payments/create',
], 'Payment failure recorded. Your cart is retained; you can retry payment for the same order.');
