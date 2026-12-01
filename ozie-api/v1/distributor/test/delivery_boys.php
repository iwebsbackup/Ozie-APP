<?php
/**
 * Ozie API — Distributor TEST: delivery boys
 * POST v1/distributor/test/delivery-boys  { "name":"Ravi", "mobile":"9876543210" }
 * GET  v1/distributor/test/delivery-boys
 * Auth: Bearer (distributor / admin)
 */
if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }

$user = require_auth();
$db   = db();
$type = strtolower((string)($user['user_type'] ?? ''));
if (!in_array($type, ['distributor', 'admin'], true)) fail('Access denied. Only distributor or admin allowed.', 403);
$distId = (int)$user['id'];

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $name   = input_str('name');
    $mobile = normalize_mobile_number(input_str('mobile'));

    $errors = [];
    if ($name === '')            $errors['name']   = 'Name required.';
    if (strlen($mobile) !== 10)  $errors['mobile'] = 'Valid 10 digit mobile required.';
    if ($errors) fail('Please fix the errors.', 422, $errors);

    $c = $db->prepare("SELECT id FROM Distributor_test_delivery_boys WHERE mobile = ? LIMIT 1");
    $c->bind_param('s', $mobile);
    $c->execute();
    $c->store_result();
    $exists = $c->num_rows > 0;
    $c->close();
    if ($exists) fail('Delivery boy with this mobile already exists.', 409);

    $ins = $db->prepare("INSERT INTO Distributor_test_delivery_boys (distributor_id, name, mobile) VALUES (?,?,?)");
    $ins->bind_param('iss', $distId, $name, $mobile);
    $ins->execute();
    $id = $ins->insert_id;
    $ins->close();

    ok(['id' => (int)$id, 'name' => $name, 'mobile' => $mobile, 'is_active' => 1], 'Delivery boy created.', 201);
}

$st = $db->prepare(
    "SELECT b.id, b.name, b.mobile, b.is_active, b.created_at,
            (SELECT COUNT(*) FROM Distributor_test_assignments a
              WHERE a.delivery_boy_id = b.id AND a.delivery_status IN ('Assigned','Started')) AS active_orders
     FROM Distributor_test_delivery_boys b
     WHERE b.distributor_id = ?
     ORDER BY b.id DESC"
);
$st->bind_param('i', $distId);
$st->execute();
$rows = $st->get_result()->fetch_all(MYSQLI_ASSOC);
$st->close();

ok(['delivery_boys' => $rows], 'Delivery boys loaded.');
