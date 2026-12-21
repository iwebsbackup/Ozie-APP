<?php
/**
 * Ozie API — Distributor TEST: live tracking of all delivery boys + today's stats
 * GET v1/distributor/test/live
 * Online = has a Started trip and pinged in the last 120 s.
 * Auth: Bearer (distributor / admin)
 */
if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }

$user = require_auth();
$db   = db();
require_once __DIR__ . '/../../delivery/test/_migrate.php';
ensure_delivery_tracking_schema($db);

$type = strtolower((string)($user['user_type'] ?? ''));
if (!in_array($type, ['distributor', 'admin'], true)) fail('Access denied. Only distributor or admin allowed.', 403);
$distId = (int)$user['id'];

const LIVE_ONLINE_WINDOW_S = 120;

// 1) all active delivery boys
$st = $db->prepare("SELECT id, name, mobile FROM Distributor_test_delivery_boys WHERE distributor_id = ? AND is_active = 1 ORDER BY name");
$st->bind_param('i', $distId);
$st->execute();
$boys = $st->get_result()->fetch_all(MYSQLI_ASSOC);
$st->close();

// 2) running trips (latest ping first -> first row per boy wins)
$st = $db->prepare(
    "SELECT a.id AS assignment_id, a.delivery_boy_id, a.distance_m, a.cur_lat, a.cur_lng, a.cur_heading,
            IF(a.cur_at IS NULL, NULL, TIMESTAMPDIFF(SECOND, a.cur_at, NOW())) AS age_s,
            TIMESTAMPDIFF(SECOND, a.started_at, NOW()) AS elapsed_s,
            o.order_number, o.retailer_name, o.address, o.latitude AS dest_lat, o.longitude AS dest_lng
     FROM Distributor_test_assignments a
     JOIN Retailer_test_orders o ON o.id = a.order_id
     WHERE a.distributor_id = ? AND a.delivery_status = 'Started'
     ORDER BY a.cur_at DESC"
);
$st->bind_param('i', $distId);
$st->execute();
$trips = $st->get_result()->fetch_all(MYSQLI_ASSOC);
$st->close();
$tripByBoy = [];
foreach ($trips as $t) {
    $bid = (int)$t['delivery_boy_id'];
    if (!isset($tripByBoy[$bid])) $tripByBoy[$bid] = $t;
}

// 3) today's totals per boy: delivered today + trips started today still running
$st = $db->prepare(
    "SELECT delivery_boy_id,
            SUM(delivery_status = 'Delivered' AND DATE(delivered_at) = CURDATE())                          AS deliveries,
            SUM(delivery_status = 'Started')                                                              AS in_progress,
            SUM(CASE WHEN (delivery_status = 'Delivered' AND DATE(delivered_at) = CURDATE())
                       OR (delivery_status = 'Started'   AND DATE(started_at)   = CURDATE())
                     THEN distance_m ELSE 0 END)                                                          AS distance_m,
            SUM(CASE WHEN delivery_status = 'Delivered' AND DATE(delivered_at) = CURDATE()
                     THEN duration_s ELSE 0 END)                                                          AS duration_s
     FROM Distributor_test_assignments
     WHERE distributor_id = ?
     GROUP BY delivery_boy_id"
);
$st->bind_param('i', $distId);
$st->execute();
$stats = [];
foreach ($st->get_result()->fetch_all(MYSQLI_ASSOC) as $r) $stats[(int)$r['delivery_boy_id']] = $r;
$st->close();

$out = [];
foreach ($boys as $b) {
    $bid = (int)$b['id'];
    $t   = $tripByBoy[$bid] ?? null;
    $s   = $stats[$bid] ?? ['deliveries' => 0, 'in_progress' => 0, 'distance_m' => 0, 'duration_s' => 0];
    $online = $t && $t['age_s'] !== null && (int)$t['age_s'] <= LIVE_ONLINE_WINDOW_S
              && $t['cur_lat'] !== null && $t['cur_lng'] !== null;
    $out[] = [
        'id'        => $bid,
        'name'      => $b['name'],
        'mobile'    => $b['mobile'],
        'is_online' => (bool)$online,
        'on_trip'   => (bool)$t,
        'lat'       => $t && $t['cur_lat'] !== null ? (float)$t['cur_lat'] : null,
        'lng'       => $t && $t['cur_lng'] !== null ? (float)$t['cur_lng'] : null,
        'heading'   => $t && $t['cur_heading'] !== null ? (int)$t['cur_heading'] : null,
        'age_s'     => $t && $t['age_s'] !== null ? (int)$t['age_s'] : null,
        'trip' => $t ? [
            'assignment_id' => (int)$t['assignment_id'],
            'order_number'  => $t['order_number'],
            'retailer_name' => $t['retailer_name'],
            'address'       => $t['address'],
            'dest_lat'      => $t['dest_lat'] !== null ? (float)$t['dest_lat'] : null,
            'dest_lng'      => $t['dest_lng'] !== null ? (float)$t['dest_lng'] : null,
            'distance_m'    => (int)$t['distance_m'],
            'elapsed_s'     => (int)$t['elapsed_s'],
        ] : null,
        'today' => [
            'deliveries'  => (int)$s['deliveries'],
            'in_progress' => (int)$s['in_progress'],
            'distance_m'  => (int)$s['distance_m'],
            'duration_s'  => (int)$s['duration_s'],
        ],
    ];
}

ok(['delivery_boys' => $out], 'Live tracking loaded.');
