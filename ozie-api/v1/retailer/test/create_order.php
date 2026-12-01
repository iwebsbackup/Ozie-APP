<?php
/**
 * Ozie API — Retailer TEST: create order + list own orders
 * POST v1/retailer/test/orders
 *   { "product_name":"Parle-G", "price":10, "quantity":50,
 *     "address":"(optional)", "latitude":28.61, "longitude":77.20 }
 *   Address rule:
 *     - latitude+longitude sent  -> current location used (address optional text)
 *     - else                     -> retailer's saved address used
 * GET  v1/retailer/test/orders?status=&page=1&limit=20
 * Auth: Bearer (retailer)
 */
if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }

$user = require_auth();
$db   = db();
require_once __DIR__ . '/../../delivery/test/_migrate.php';
ensure_delivery_tracking_schema($db);
$type = strtolower((string)($user['user_type'] ?? ''));
if ($type !== 'retailer') fail('Access denied. Only retailer allowed.', 403);
$uid = (int)$user['id'];

// ── GET: my orders ─────────────────────────────────────────────
if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    $limit  = min(100, max(1, (int)($_GET['limit'] ?? 20)));
    $page   = max(1, (int)($_GET['page'] ?? 1));
    $offset = ($page - 1) * $limit;
    $status = trim($_GET['status'] ?? '');

    // + delivery info so retailer can see "where is my order"
    $sql = "SELECT o.*, a.id AS assignment_id, a.delivery_status, a.assigned_at,
                   a.started_at, a.delivered_at, a.distance_m, a.duration_s,
                   a.cur_lat, a.cur_lng, a.cur_heading, a.cur_at,
                   b.name AS delivery_boy_name, b.mobile AS delivery_boy_mobile
            FROM Retailer_test_orders o
            LEFT JOIN Distributor_test_assignments a ON a.order_id = o.id
            LEFT JOIN Distributor_test_delivery_boys b ON b.id = a.delivery_boy_id
            WHERE o.retailer_id = ?";
    if ($status !== '') $sql .= " AND o.status = ?";
    $sql .= " ORDER BY o.id DESC LIMIT ?, ?";
    $st = $db->prepare($sql);
    if ($status !== '') $st->bind_param('isii', $uid, $status, $offset, $limit);
    else                $st->bind_param('iii', $uid, $offset, $limit);
    $st->execute();
    $rows = $st->get_result()->fetch_all(MYSQLI_ASSOC);
    $st->close();
    ok(['orders' => $rows, 'page' => $page, 'limit' => $limit], 'Orders loaded.');
}

// ── POST: create order ─────────────────────────────────────────
$product = input_str('product_name');
$price   = (float)(json_body()['price'] ?? 0);
$qty     = (int)(json_body()['quantity'] ?? 0);

$errors = [];
if ($product === '') $errors['product_name'] = 'Product name required.';
if ($price <= 0)     $errors['price']        = 'Price must be greater than 0.';
if ($qty <= 0)       $errors['quantity']     = 'Quantity must be at least 1.';
if ($errors) fail('Please fix the errors.', 422, $errors);

$total = round($price * $qty, 2);

// Retailer info
$st = $db->prepare("SELECT name, mobile, address, city, state, pincode, gps_coordinates FROM retailer WHERE user_id = ? LIMIT 1");
$st->bind_param('i', $uid);
$st->execute();
$ret = $st->get_result()->fetch_assoc() ?: [];
$st->close();

$retName   = $ret['name']   ?? ($user['name']   ?? '');
$retMobile = $ret['mobile'] ?? ($user['mobile'] ?? '');

// Address: current location first, else retailer's original
$body = json_body();
$hasLoc = isset($body['latitude'], $body['longitude'])
       && is_numeric($body['latitude']) && is_numeric($body['longitude'])
       && (float)$body['latitude'] >= -90  && (float)$body['latitude']  <= 90
       && (float)$body['longitude'] >= -180 && (float)$body['longitude'] <= 180
       && !((float)$body['latitude'] == 0 && (float)$body['longitude'] == 0);

if ($hasLoc) {
    $lat = (float)$body['latitude'];
    $lng = (float)$body['longitude'];
    $addr = input_str('address');
    if ($addr === '') $addr = "Current location ($lat, $lng)";
    $source = 'current_location';
} else {
    $parts = array_filter([$ret['address'] ?? '', $ret['city'] ?? '', $ret['state'] ?? '', $ret['pincode'] ?? ''],
                          fn($v) => trim((string)$v) !== '');
    $addr = implode(', ', $parts);
    if ($addr === '') $addr = input_str('address');
    if ($addr === '') fail('No address found. Send latitude/longitude or address.', 422);
    $lat = $lng = null;
    if (!empty($ret['gps_coordinates']) && strpos($ret['gps_coordinates'], ',') !== false) {
        [$a, $b] = array_map('trim', explode(',', $ret['gps_coordinates'], 2));
        if (is_numeric($a) && is_numeric($b)) { $lat = (float)$a; $lng = (float)$b; }
    }
    $source = 'retailer_address';
}

$orderNo = 'RTO-' . date('ymd') . '-' . strtoupper(substr(bin2hex(random_bytes(3)), 0, 5));

$ins = $db->prepare(
    "INSERT INTO Retailer_test_orders
     (order_number, retailer_id, retailer_name, retailer_mobile, product_name, price, quantity,
      total_amount, address, latitude, longitude, address_source, status)
     VALUES (?,?,?,?,?,?,?,?,?,?,?,?, 'Pending')"
);
$ins->bind_param('sisssdidsdds', $orderNo, $uid, $retName, $retMobile, $product, $price, $qty,
                 $total, $addr, $lat, $lng, $source);
$ins->execute();
$newId = $ins->insert_id;
$ins->close();

ok([
    'id'             => (int)$newId,
    'order_number'   => $orderNo,
    'product_name'   => $product,
    'price'          => $price,
    'quantity'       => $qty,
    'total_amount'   => $total,
    'address'        => $addr,
    'latitude'       => $lat,
    'longitude'      => $lng,
    'address_source' => $source,
    'status'         => 'Pending',
], 'Order placed.', 201);
