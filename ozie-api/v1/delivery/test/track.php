<?php
/**
 * Ozie API — Delivery boy TEST: live location ping while a delivery is Started
 * POST v1/delivery/test/track { "assignment_id": 3, "latitude": 28.6, "longitude": 77.2, "heading": 120 }
 * Stores last position (for retailer/distributor live view) and accumulates a
 * server-side distance as a fallback for the final trip distance.
 * Auth: Bearer (delivery boy token)
 */
if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }
require_once __DIR__ . '/_auth.php';

$db    = db();
require_once __DIR__ . '/_migrate.php';
ensure_delivery_tracking_schema($db);
$boy   = require_delivery_boy();
$boyId = (int)$boy['id'];

$body = json_body();
$aid  = (int)($body['assignment_id'] ?? 0);
$lat  = $body['latitude']  ?? null;
$lng  = $body['longitude'] ?? null;
if ($aid <= 0) fail('assignment_id is required.', 422);
if (!is_numeric($lat) || !is_numeric($lng) || abs((float)$lat) > 90 || abs((float)$lng) > 180
    || ((float)$lat == 0 && (float)$lng == 0)) fail('Valid latitude/longitude required.', 422);
$lat = (float)$lat; $lng = (float)$lng;
$heading = isset($body['heading']) && is_numeric($body['heading']) ? ((int)round((float)$body['heading']) % 360 + 360) % 360 : null;

$st = $db->prepare(
    "SELECT cur_lat, cur_lng, UNIX_TIMESTAMP(cur_at) AS ts, UNIX_TIMESTAMP(NOW()) AS now_ts, distance_m
     FROM Distributor_test_assignments
     WHERE id = ? AND delivery_boy_id = ? AND delivery_status = 'Started' LIMIT 1"
);
$st->bind_param('ii', $aid, $boyId);
$st->execute();
$a = $st->get_result()->fetch_assoc();
$st->close();
if (!$a) fail('No active delivery.', 404);

$add = 0;
if ($a['cur_lat'] !== null && $a['cur_lng'] !== null) {
    $R = 6371000.0;
    $p1 = deg2rad((float)$a['cur_lat']); $p2 = deg2rad($lat);
    $dp = $p2 - $p1; $dl = deg2rad($lng - (float)$a['cur_lng']);
    $h  = sin($dp / 2) ** 2 + cos($p1) * cos($p2) * sin($dl / 2) ** 2;
    $d  = 2 * $R * asin(min(1, sqrt($h)));
    $dt = max(1, (int)$a['now_ts'] - (int)($a['ts'] ?: $a['now_ts']));
    // ignore GPS jitter (<8 m) and teleports (>45 m/s ~ 160 km/h)
    if ($d >= 8 && ($d / $dt) <= 45) $add = (int)round($d);
}

$up = $db->prepare(
    "UPDATE Distributor_test_assignments
     SET cur_lat = ?, cur_lng = ?, cur_heading = ?, cur_at = NOW(), distance_m = distance_m + ?
     WHERE id = ? AND delivery_boy_id = ? AND delivery_status = 'Started'"
);
$up->bind_param('ddiiii', $lat, $lng, $heading, $add, $aid, $boyId);
$up->execute();
$up->close();

// breadcrumb for the distributor's live path (first ping, or moved >= 8 m)
if ($add > 0 || $a['cur_lat'] === null) {
    $bp = $db->prepare("INSERT INTO Distributor_test_track_points (assignment_id, delivery_boy_id, lat, lng, heading) VALUES (?,?,?,?,?)");
    $bp->bind_param('iiddi', $aid, $boyId, $lat, $lng, $heading);
    $bp->execute();
    $bp->close();
}

ok(['assignment_id' => $aid, 'distance_m' => (int)$a['distance_m'] + $add], 'Location saved.');
