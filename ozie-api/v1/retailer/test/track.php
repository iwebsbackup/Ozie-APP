<?php
/**
 * Ozie API — Retailer TEST: live tracking of ONE own order
 * GET v1/retailer/test/track?order_id=5
 * Returns order + delivery boy + last live position (while delivery is Started).
 * Auth: Bearer (retailer)
 */
if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }

$user = require_auth();
$db   = db();
require_once __DIR__ . '/../../delivery/test/_migrate.php';
ensure_delivery_tracking_schema($db);

if (strtolower((string)($user['user_type'] ?? '')) !== 'retailer') fail('Access denied. Only retailer allowed.', 403);
$uid = (int)$user['id'];
$oid = (int)($_GET['order_id'] ?? 0);
if ($oid <= 0) fail('order_id is required.', 422);

$st = $db->prepare(
    "SELECT o.*, a.id AS assignment_id, a.delivery_status, a.assigned_at, a.started_at, a.delivered_at,
            a.distance_m, a.duration_s, a.cur_lat, a.cur_lng, a.cur_heading,
            IF(a.cur_at IS NULL, NULL, TIMESTAMPDIFF(SECOND, a.cur_at, NOW())) AS cur_age_s,
            b.name AS delivery_boy_name, b.mobile AS delivery_boy_mobile
     FROM Retailer_test_orders o
     LEFT JOIN Distributor_test_assignments a ON a.order_id = o.id
     LEFT JOIN Distributor_test_delivery_boys b ON b.id = a.delivery_boy_id
     WHERE o.id = ? AND o.retailer_id = ? LIMIT 1"
);
$st->bind_param('ii', $oid, $uid);
$st->execute();
$r = $st->get_result()->fetch_assoc();
$st->close();
if (!$r) fail('Order not found.', 404);

$live = ($r['delivery_status'] === 'Started' && $r['cur_lat'] !== null && $r['cur_lng'] !== null);

ok([
    'order' => $r,
    'tracking' => [
        'is_live'     => $live,
        'cur_lat'     => $live ? (float)$r['cur_lat'] : null,
        'cur_lng'     => $live ? (float)$r['cur_lng'] : null,
        'cur_heading' => $r['cur_heading'] !== null ? (int)$r['cur_heading'] : null,
        'cur_age_s'   => $r['cur_age_s'] !== null ? (int)$r['cur_age_s'] : null,
    ],
], 'Tracking loaded.');
