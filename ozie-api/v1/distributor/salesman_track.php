<?php
/**
 * Ozie API — Distributor: one salesman's day-wise track
 * GET v1/distributor/salesman-track?user_id=12&from=2026-11-09&to=2026-11-09
 * user_id = salesman.user_id. Max 31 days per request.
 * Auth: Bearer (distributor / admin)
 */
if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }
require_once dirname(__DIR__, 2) . '/lib/tracking_helpers.php';

$user = require_auth();
$db   = db();
$type = strtolower((string) ($user['user_type'] ?? ''));
if (!in_array($type, ['distributor', 'admin'], true)) {
    fail('Access denied. Only distributor or admin allowed.', 403);
}

$uid  = (int) ($_GET['user_id'] ?? 0);
$from = (string) ($_GET['from'] ?? date('Y-m-d'));
$to   = (string) ($_GET['to'] ?? $from);
if (!preg_match('/^\d{4}-\d{2}-\d{2}$/', $from)) $from = date('Y-m-d');
if (!preg_match('/^\d{4}-\d{2}-\d{2}$/', $to))   $to   = $from;
if ($from > $to) { $t = $from; $from = $to; $to = $t; }
if ((strtotime($to) - strtotime($from)) / 86400 > 30) $from = date('Y-m-d', strtotime($to . ' -30 days'));
if ($uid <= 0) fail('user_id is required.', 422);

$chk = $db->prepare("SELECT id, name FROM salesman WHERE user_id = ? LIMIT 1");
$chk->bind_param('i', $uid);
$chk->execute();
$sm = $chk->get_result()->fetch_assoc();
$chk->close();
if (!$sm) fail('Salesman not found.', 404);

$a = $from . ' 00:00:00';
$b = $to . ' 23:59:59';

$trkByDate = [];
$st = $db->prepare("SELECT latitude, longitude, accuracy, speed, created_at
                    FROM salesperson_tracking
                    WHERE user_id = ? AND created_at BETWEEN ? AND ?
                    ORDER BY created_at ASC, id ASC");
$st->bind_param('iss', $uid, $a, $b);
$st->execute();
$rs = $st->get_result();
while ($rs && ($r = $rs->fetch_assoc())) $trkByDate[substr($r['created_at'], 0, 10)][] = $r;
$st->close();

$visByDate = [];
$allVisits = [];
try {
    $sv = $db->prepare("SELECT * FROM salesman_visits
                        WHERE salesman_id = ? AND DATE(visit_date) BETWEEN ? AND ?
                        ORDER BY visit_date ASC");
    $sv->bind_param('iss', $uid, $from, $to);
    $sv->execute();
    $rv = $sv->get_result();
    while ($rv && ($r = $rv->fetch_assoc())) {
        $visByDate[date('Y-m-d', strtotime($r['visit_date']))][] = $r;
        $allVisits[] = $r;
    }
    $sv->close();
} catch (\Throwable $e) { /* visits table missing -> no visits */ }
$vendorMap = trk_vendorMap($db, $allVisits);

$days = [];
for ($t = strtotime($from); $t <= strtotime($to); $t += 86400) {
    $d = date('Y-m-d', $t);
    $day = trk_buildDayTrack($d, $trkByDate[$d] ?? [], $visByDate[$d] ?? [], $vendorMap);
    unset($day['debug']);
    $day['label'] = date('D, d M Y', $t);
    $days[] = $day;
}

ok([
    'user_id' => $uid,
    'name'    => (string) $sm['name'],
    'from'    => $from,
    'to'      => $to,
    'days'    => $days,
], 'Track fetched.');
