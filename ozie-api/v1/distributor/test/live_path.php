<?php
/**
 * Ozie API — Distributor TEST: path travelled so far on one trip
 * GET v1/distributor/test/live-path?assignment_id=3
 * Returns [[lat,lng],...] oldest -> newest.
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
$aid    = (int)($_GET['assignment_id'] ?? 0);
if ($aid <= 0) fail('assignment_id is required.', 422);

$c = $db->prepare("SELECT id FROM Distributor_test_assignments WHERE id = ? AND distributor_id = ? LIMIT 1");
$c->bind_param('ii', $aid, $distId);
$c->execute();
$c->store_result();
$found = $c->num_rows > 0;
$c->close();
if (!$found) fail('Assignment not found.', 404);

$st = $db->prepare("SELECT lat, lng FROM Distributor_test_track_points WHERE assignment_id = ? ORDER BY id ASC LIMIT 5000");
$st->bind_param('i', $aid);
$st->execute();
$pts = [];
$res = $st->get_result();
while ($r = $res->fetch_assoc()) $pts[] = [(float)$r['lat'], (float)$r['lng']];
$st->close();

ok(['assignment_id' => $aid, 'points' => $pts], 'Path loaded.');
