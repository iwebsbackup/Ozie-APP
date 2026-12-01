<?php
/**
 * Ozie API — Distributor: salesman live list
 * GET v1/distributor/salesmen
 * Auth: Bearer (distributor / admin)
 * Returns every Active salesman with live status (moving / stop / offline),
 * last known position, last-active text. Same logic as web view-reports.php.
 */
if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }

$user = require_auth();
$db   = db();
$type = strtolower((string) ($user['user_type'] ?? ''));
if (!in_array($type, ['distributor', 'admin'], true)) {
    fail('Access denied. Only distributor or admin allowed.', 403);
}

$hasHeading = false;
try {
    $hc = $db->query("SHOW COLUMNS FROM salesperson_tracking LIKE 'heading'");
    $hasHeading = $hc && $hc->num_rows > 0;
} catch (\Throwable $e) {}

$build = function (int $level) use ($hasHeading) {
    $pres = $level >= 1;
    return "SELECT s.id AS salesman_id, s.user_id, s.name,
                   t.latitude, t.longitude, t.speed, t.accuracy, t.created_at AS last_ping,
                   UNIX_TIMESTAMP(t.created_at) AS last_ping_ts"
        . ($hasHeading ? ", t.heading AS last_heading" : "")
        . ($pres ? ", p.is_online AS p_online, p.updated_ts AS p_ts" : "")
        . ($level >= 2 ? ", p.last_seen_ts AS p_seen" : "") . "
            FROM salesman s
            LEFT JOIN (
                SELECT t1.* FROM salesperson_tracking t1
                INNER JOIN (
                    SELECT user_id, MAX(created_at) AS max_created
                    FROM salesperson_tracking GROUP BY user_id
                ) t2 ON t1.user_id = t2.user_id AND t1.created_at = t2.max_created
            ) t ON s.user_id = t.user_id "
        . ($pres ? "LEFT JOIN salesman_presence p ON p.user_id = s.user_id " : "") . "
            WHERE s.status = 'Active'
            ORDER BY s.name ASC";
};

$res = false;
foreach ([2, 1, 0] as $lvl) {
    try { $res = $db->query($build($lvl)); } catch (\Throwable $e) { $res = false; }
    if ($res) break;
}

$out = [];
$counts = ['moving' => 0, 'stop' => 0, 'offline' => 0];
if ($res) {
    while ($row = $res->fetch_assoc()) {
        $status = 'offline';
        $speed  = isset($row['speed']) ? (float) $row['speed'] : 0.0;
        $lat = isset($row['latitude'])  ? (float) $row['latitude']  : null;
        $lng = isset($row['longitude']) ? (float) $row['longitude'] : null;
        $lastActive = 'Never';

        if (!empty($row['last_ping'])) {
            $pingTs = $row['last_ping_ts'] !== null ? (int) $row['last_ping_ts'] : strtotime($row['last_ping']);
            $diff = max(0, time() - $pingTs);
            if ($diff < 60)        $lastActive = 'Just now';
            elseif ($diff < 3600)  $lastActive = floor($diff / 60) . ' mins ago';
            elseif ($diff < 86400) $lastActive = floor($diff / 3600) . ' hrs ago';
            else                   $lastActive = floor($diff / 86400) . ' days ago';
            if ($diff <= 120) $status = ($speed > 0.05) ? 'moving' : 'stop';
        }

        if (array_key_exists('p_online', $row) && $row['p_online'] !== null) {
            if ((int) $row['p_online'] === 0) {
                $status = 'offline';
            } elseif (!empty($row['p_seen']) && (int) $row['p_seen'] > 0) {
                if ((time() - (int) $row['p_seen']) <= 120)      $status = ($speed > 0.05) ? 'moving' : 'stop';
                elseif ((time() - (int) $row['p_ts']) <= 120)    $status = 'stop';
                else                                              $status = 'offline';
            } elseif ($status === 'offline' && (time() - (int) $row['p_ts']) <= 120) {
                $status = 'stop';
            }
        }
        $counts[$status]++;

        $out[] = [
            'id'          => (int) $row['salesman_id'],
            'user_id'     => (int) $row['user_id'],
            'name'        => (string) $row['name'],
            'status'      => $status,
            'speed'       => $speed,
            'accuracy'    => isset($row['accuracy']) ? (float) $row['accuracy'] : null,
            'last_active' => $lastActive,
            'last_ping'   => $row['last_ping'],
            'lat'         => $lat,
            'lng'         => $lng,
            'heading'     => ($status !== 'offline' && isset($row['last_heading']) && $row['last_heading'] !== null)
                                ? (float) $row['last_heading'] : null,
        ];
    }
}

ok(['salesmen' => $out, 'counts' => $counts, 'total' => count($out)], 'Salesmen fetched.');
