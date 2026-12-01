<?php
/**
 * Ozie API — Distributor TEST: assign accepted order to delivery boy
 * POST v1/distributor/test/assign-order  { "order_id": 5, "delivery_boy_id": 2 }
 * GET  v1/distributor/test/assign-order?filter=unassigned|assigned|all   (accepted orders)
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

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $orderId = (int)(json_body()['order_id'] ?? 0);
    $boyId   = (int)(json_body()['delivery_boy_id'] ?? 0);
    if ($orderId <= 0) fail('order_id is required.', 422);
    if ($boyId <= 0)   fail('delivery_boy_id is required.', 422);

    $st = $db->prepare("SELECT id, order_number, retailer_id, status FROM Retailer_test_orders WHERE id = ? LIMIT 1");
    $st->bind_param('i', $orderId);
    $st->execute();
    $o = $st->get_result()->fetch_assoc();
    $st->close();
    if (!$o) fail('Order not found.', 404);
    if ($o['status'] !== 'Accepted') fail('Only accepted orders can be assigned.', 409);

    $st = $db->prepare("SELECT id, name, is_active FROM Distributor_test_delivery_boys WHERE id = ? AND distributor_id = ? LIMIT 1");
    $st->bind_param('ii', $boyId, $distId);
    $st->execute();
    $boy = $st->get_result()->fetch_assoc();
    $st->close();
    if (!$boy) fail('Delivery boy not found.', 404);
    if ((int)$boy['is_active'] !== 1) fail('Delivery boy is inactive.', 409);

    $c = $db->prepare("SELECT id FROM Distributor_test_assignments WHERE order_id = ? LIMIT 1");
    $c->bind_param('i', $orderId);
    $c->execute();
    $c->store_result();
    $already = $c->num_rows > 0;
    $c->close();
    if ($already) fail('Order already assigned.', 409);

    $ins = $db->prepare("INSERT INTO Distributor_test_assignments (order_id, delivery_boy_id, distributor_id) VALUES (?,?,?)");
    $ins->bind_param('iii', $orderId, $boyId, $distId);
    $ins->execute();
    $aid = $ins->insert_id;
    $ins->close();

    // Notify retailer
    $msg   = "$distName assigned delivery boy {$boy['name']} for your order #{$o['order_number']}.";
    $retId = (int)$o['retailer_id'];
    $n = $db->prepare("INSERT INTO notifications (user_id,type,message,related_id,is_read,created_at) VALUES (?,'retailer',?,?,0,NOW())");
    $n->bind_param('isi', $retId, $msg, $orderId);
    $n->execute();
    $n->close();

    ok([
        'assignment_id'   => (int)$aid,
        'order_id'        => $orderId,
        'order_number'    => $o['order_number'],
        'delivery_boy_id' => $boyId,
        'delivery_boy'    => $boy['name'],
        'delivery_status' => 'Assigned',
    ], 'Order assigned.', 201);
}

// GET: accepted orders (+ who has them)
$filter = strtolower(trim($_GET['filter'] ?? 'unassigned'));
$having = '';
if ($filter === 'unassigned') $having = 'AND a.id IS NULL';
if ($filter === 'assigned')   $having = 'AND a.id IS NOT NULL';

$st = $db->query(
    "SELECT o.id AS order_id, o.order_number, o.retailer_name, o.retailer_mobile,
            o.product_name, o.price, o.quantity, o.total_amount, o.address, o.latitude, o.longitude,
            a.id AS assignment_id, a.delivery_status, a.assigned_at,
            a.started_at, a.delivered_at, a.distance_m, a.duration_s,
            b.id AS delivery_boy_id, b.name AS delivery_boy_name, b.mobile AS delivery_boy_mobile
     FROM Retailer_test_orders o
     LEFT JOIN Distributor_test_assignments a ON a.order_id = o.id
     LEFT JOIN Distributor_test_delivery_boys b ON b.id = a.delivery_boy_id
     WHERE o.status = 'Accepted' $having
     ORDER BY o.id DESC LIMIT 200"
);
ok(['orders' => $st->fetch_all(MYSQLI_ASSOC)], 'Accepted orders loaded.');
