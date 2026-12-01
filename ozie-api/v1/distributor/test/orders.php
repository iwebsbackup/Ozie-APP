<?php
/**
 * Ozie API — Distributor TEST: see retailer test orders + accept/reject
 * GET  v1/distributor/test/orders?status=Pending&page=1&limit=20&search=
 * POST v1/distributor/test/orders   { "order_id": 5, "action": "accept"|"reject" }
 * Auth: Bearer (distributor / admin)
 */
if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }

$user = require_auth();
$db   = db();
require_once __DIR__ . '/../../delivery/test/_migrate.php';
ensure_delivery_tracking_schema($db);
$type = strtolower((string)($user['user_type'] ?? ''));
if (!in_array($type, ['distributor', 'admin'], true)) fail('Access denied. Only distributor or admin allowed.', 403);
$distId   = (int)$user['id'];
$distName = (string)($user['name'] ?? 'Distributor');

// ── POST: accept / reject ──────────────────────────────────────
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $orderId = (int)(json_body()['order_id'] ?? 0);
    $action  = strtolower(input_str('action'));
    if ($orderId <= 0) fail('order_id is required.', 422);
    if (!in_array($action, ['accept', 'reject'], true)) fail('action must be accept or reject.', 422);

    $st = $db->prepare("SELECT id, order_number, retailer_id, status FROM Retailer_test_orders WHERE id = ? LIMIT 1");
    $st->bind_param('i', $orderId);
    $st->execute();
    $o = $st->get_result()->fetch_assoc();
    $st->close();
    if (!$o) fail('Order not found.', 404);
    if ($o['status'] !== 'Pending') fail('Order already ' . strtolower($o['status']) . '.', 409);

    $new = $action === 'accept' ? 'Accepted' : 'Rejected';
    $up = $db->prepare("UPDATE Retailer_test_orders SET status = ?, accepted_by = ?, accepted_at = NOW() WHERE id = ? AND status = 'Pending'");
    $up->bind_param('sii', $new, $distId, $orderId);
    $up->execute();
    $changed = $up->affected_rows;
    $up->close();
    if ($changed === 0) fail('Order already processed.', 409);

    // Notify retailer
    $msg = "$distName has $new your order #{$o['order_number']}.";
    $retId = (int)$o['retailer_id'];
    $n = $db->prepare("INSERT INTO notifications (user_id,type,message,related_id,is_read,created_at) VALUES (?,'retailer',?,?,0,NOW())");
    $n->bind_param('isi', $retId, $msg, $orderId);
    $n->execute();
    $n->close();

    ok(['order_id' => $orderId, 'order_number' => $o['order_number'], 'status' => $new], "Order $new.");
}

// ── GET: list ──────────────────────────────────────────────────
$limit  = min(100, max(1, (int)($_GET['limit'] ?? 20)));
$page   = max(1, (int)($_GET['page'] ?? 1));
$offset = ($page - 1) * $limit;
$status = trim($_GET['status'] ?? 'Pending');
$search = trim($_GET['search'] ?? '');

$where = []; $types = ''; $params = [];
if ($status !== '' && strtolower($status) !== 'all') { $where[] = 'o.status = ?'; $types .= 's'; $params[] = $status; }
if ($search !== '') {
    $where[] = '(o.order_number LIKE ? OR o.retailer_name LIKE ? OR o.product_name LIKE ?)';
    $like = "%$search%"; $types .= 'sss'; array_push($params, $like, $like, $like);
}
$w = $where ? 'WHERE ' . implode(' AND ', $where) : '';

$c = $db->prepare("SELECT COUNT(*) AS t FROM Retailer_test_orders o $w");
if ($params) $c->bind_param($types, ...$params);
$c->execute();
$total = (int)$c->get_result()->fetch_assoc()['t'];
$c->close();

$st = $db->prepare(
    "SELECT o.*, a.id AS assignment_id, a.delivery_status, a.assigned_at,
            a.started_at, a.delivered_at, a.distance_m, a.duration_s,
            b.name AS delivery_boy_name, b.mobile AS delivery_boy_mobile
     FROM Retailer_test_orders o
     LEFT JOIN Distributor_test_assignments a ON a.order_id = o.id
     LEFT JOIN Distributor_test_delivery_boys b ON b.id = a.delivery_boy_id
     $w ORDER BY o.id DESC LIMIT ?, ?"
);
$p2 = array_merge($params, [$offset, $limit]);
$st->bind_param($types . 'ii', ...$p2);
$st->execute();
$rows = $st->get_result()->fetch_all(MYSQLI_ASSOC);
$st->close();

ok([
    'orders' => $rows,
    'pagination' => [
        'current_page' => $page, 'limit' => $limit, 'total_items' => $total,
        'total_pages' => max(1, (int)ceil($total / $limit)),
    ],
], 'Orders loaded.');
