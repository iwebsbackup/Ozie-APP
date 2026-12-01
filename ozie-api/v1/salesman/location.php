<?php
/**
 * Ozie API — Salesman live location
 * Endpoint: POST /v1/salesman/location   (already routed in index.php)
 *
 * Body (batch, used by the app so offline points are not lost):
 *   { "points": [ {"latitude":27.33,"longitude":88.61,"accuracy":8.5,"speed":12.4,"recorded_ts":1730000000}, ... ] }
 * Body (single): { "latitude":..., "longitude":..., "accuracy":..., "speed":... }
 *   speed = km/h, recorded_ts = unix seconds (optional, defaults to now)
 */
if (!defined('OZIE_API')) {
    http_response_code(403);
    exit('Direct access not permitted.');
}

$user = require_auth();
$db = db();
$uid = (int) $user['id'];

// only salesmen may write tracking rows
$isSalesman = strtolower((string) ($user['user_type'] ?? '')) === 'salesman';
if (!$isSalesman) {
    $chk = $db->prepare("SELECT id FROM salesman WHERE user_id = ? LIMIT 1");
    $chk->bind_param('i', $uid);
    $chk->execute();
    $isSalesman = (bool) $chk->get_result()->fetch_assoc();
    $chk->close();
}
if (!$isSalesman)
    fail('Only salesman accounts can send location.', 403);

$body = json_body();
$points = (isset($body['points']) && is_array($body['points'])) ? $body['points'] : [$body];
$points = array_slice($points, 0, 200);

// heading column (phone compass 0-359). Added automatically the first time.
$hasHeading = false;
try {
    $c = $db->query("SHOW COLUMNS FROM salesperson_tracking LIKE 'heading'");
    $hasHeading = $c && $c->num_rows > 0;
    if (!$hasHeading) {
        $db->query("ALTER TABLE salesperson_tracking ADD COLUMN heading SMALLINT NULL");
        $hasHeading = true;
    }
} catch (\Throwable $e) {
    $hasHeading = false;
}

$stmt = $hasHeading
    ? $db->prepare("INSERT INTO salesperson_tracking (user_id, latitude, longitude, accuracy, speed, heading, created_at)
                    VALUES (?, ?, ?, ?, ?, ?, FROM_UNIXTIME(?))")
    : $db->prepare("INSERT INTO salesperson_tracking (user_id, latitude, longitude, accuracy, speed, created_at)
                    VALUES (?, ?, ?, ?, ?, FROM_UNIXTIME(?))");

$saved = 0;
$now = time();
foreach ($points as $p) {
    if (!is_array($p) || !isset($p['latitude'], $p['longitude']))
        continue;
    $lat = (float) $p['latitude'];
    $lng = (float) $p['longitude'];
    if ($lat < -90 || $lat > 90 || $lng < -180 || $lng > 180)
        continue;
    if (abs($lat) < 0.0001 && abs($lng) < 0.0001)
        continue;      // (0,0) = no fix

    $acc = isset($p['accuracy']) ? max(0.0, (float) $p['accuracy']) : 0.0;
    $spd = isset($p['speed']) ? max(0.0, (float) $p['speed']) : 0.0;

    // keep the device's capture time for queued points, but never trust wild values
    $ts = isset($p['recorded_ts']) ? (int) $p['recorded_ts'] : $now;
    if ($ts > $now || $ts < $now - 3 * 86400)
        $ts = $now;   // future = phone clock wrong -> use server time

    if ($hasHeading) {
        $hd = (isset($p['heading']) && is_numeric($p['heading'])) ? ((int) round((float) $p['heading']) % 360 + 360) % 360 : null;
        $stmt->bind_param('iddddii', $uid, $lat, $lng, $acc, $spd, $hd, $ts);
    } else {
        $stmt->bind_param('iddddi', $uid, $lat, $lng, $acc, $spd, $ts);
    }
    $stmt->execute();
    $saved++;
}
$stmt->close();

// stamp SERVER time of this upload (web panel uses it for online/offline, phone clock can't fake it)
if ($saved > 0) {
    try {
        $seen = $db->prepare("UPDATE salesman_presence SET last_seen_ts = ? WHERE user_id = ?");
        $seen->bind_param('ii', $now, $uid);
        $seen->execute();
        $seen->close();
    } catch (\Throwable $e) { /* presence table not created yet */
    }
}

ok(['saved' => $saved], 'Location saved.');