<?php
/**
 * Ozie API — Delivery boy TEST: assigned orders, start delivery, mark delivered
 * GET  v1/delivery/test/orders?status=Assigned|Delivered|all   (default Assigned;
 *      "Assigned" also returns trips already Started = still pending)
 * POST v1/delivery/test/orders
 *   { "assignment_id": 3, "action": "start",     "latitude": 28.6, "longitude": 77.2 }
 *   { "assignment_id": 3, "action": "delivered", "latitude": 28.6, "longitude": 77.2, "distance_m": 4210 }
 * Auth: Bearer (delivery boy token from v1/delivery/test/login)
 */
if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }
require_once __DIR__ . '/_auth.php';

$db    = db();
require_once __DIR__ . '/_migrate.php';
ensure_delivery_tracking_schema($db);
$boy   = require_delivery_boy();
$boyId = (int)$boy['id'];

function dt_valid_coord($lat, $lng): bool
{
    return is_numeric($lat) && is_numeric($lng)
        && (float)$lat >= -90 && (float)$lat <= 90
        && (float)$lng >= -180 && (float)$lng <= 180
        && !((float)$lat == 0 && (float)$lng == 0);
}

function dt_fmt_duration(int $s): string
{
    if ($s < 60) return $s . ' sec';
    $h = intdiv($s, 3600); $m = intdiv($s % 3600, 60);
    return $h > 0 ? "{$h} hr {$m} min" : "{$m} min";
}

function dt_fmt_distance(int $m): string
{
    return $m >= 1000 ? number_format($m / 1000, 2) . ' km' : $m . ' m';
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $body   = json_body();
    $aid    = (int)($body['assignment_id'] ?? 0);
    $action = strtolower(input_str('action'));
    if ($aid <= 0) fail('assignment_id is required.', 422);
    if (!in_array($action, ['start', 'delivered'], true)) fail('action must be start or delivered.', 422);

    $hasLoc = dt_valid_coord($body['latitude'] ?? null, $body['longitude'] ?? null);
    $lat = $hasLoc ? (float)$body['latitude']  : null;
    $lng = $hasLoc ? (float)$body['longitude'] : null;

    // Assignment + order (must belong to this boy)
    $st = $db->prepare(
        "SELECT a.id, a.delivery_status, a.distance_m, o.id AS order_id, o.order_number, o.retailer_id
         FROM Distributor_test_assignments a
         JOIN Retailer_test_orders o ON o.id = a.order_id
         WHERE a.id = ? AND a.delivery_boy_id = ? LIMIT 1"
    );
    $st->bind_param('ii', $aid, $boyId);
    $st->execute();
    $a = $st->get_result()->fetch_assoc();
    $st->close();
    if (!$a) fail('Assignment not found.', 404);
    $retId = (int)$a['retailer_id'];

    if ($action === 'start') {
        if ($a['delivery_status'] === 'Delivered') fail('Order already delivered.', 409);
        if ($a['delivery_status'] === 'Started') {
            // idempotent: resume trip, do not reset the clock
            ok(['assignment_id' => $aid, 'delivery_status' => 'Started', 'resumed' => true], 'Delivery already started.');
        }
        $up = $db->prepare(
            "UPDATE Distributor_test_assignments
             SET delivery_status='Started', started_at=NOW(), start_lat=?, start_lng=?,
                 cur_lat=?, cur_lng=?, cur_at=NOW(), distance_m=0, duration_s=0
             WHERE id = ? AND delivery_boy_id = ? AND delivery_status = 'Assigned'"
        );
        $up->bind_param('ddddii', $lat, $lng, $lat, $lng, $aid, $boyId);
        $up->execute();
        $n = $up->affected_rows;
        $up->close();
        if ($n === 0) fail('Could not start delivery.', 409);

        if ($hasLoc) {
            $bp = $db->prepare("INSERT INTO Distributor_test_track_points (assignment_id, delivery_boy_id, lat, lng) VALUES (?,?,?,?)");
            $bp->bind_param('iidd', $aid, $boyId, $lat, $lng);
            $bp->execute();
            $bp->close();
        }

        $msg = "{$boy['name']} is out for delivery with your order #{$a['order_number']}.";
        $nn = $db->prepare("INSERT INTO notifications (user_id,type,message,related_id,is_read,created_at) VALUES (?,'retailer',?,?,0,NOW())");
        $oid = (int)$a['order_id'];
        $nn->bind_param('isi', $retId, $msg, $oid);
        $nn->execute();
        $nn->close();

        ok(['assignment_id' => $aid, 'delivery_status' => 'Started'], 'Delivery started.');
    }

    // ── delivered ──
    if ($a['delivery_status'] === 'Delivered') fail('Order already delivered.', 409);
    if ($a['delivery_status'] !== 'Started')   fail('Start the delivery first.', 409);

    // distance: client GPS-walked value; fall back to server-tracked pings
    $clientDist = (int)round((float)($body['distance_m'] ?? 0));
    $clientDist = max(0, min($clientDist, 5000000));
    $finalDist  = $clientDist > 0 ? $clientDist : (int)$a['distance_m'];

    $up = $db->prepare(
        "UPDATE Distributor_test_assignments
         SET delivery_status='Delivered', delivered_at=NOW(),
             delivered_lat=?, delivered_lng=?,
             distance_m=?, duration_s=GREATEST(0, TIMESTAMPDIFF(SECOND, started_at, NOW()))
         WHERE id = ? AND delivery_boy_id = ? AND delivery_status = 'Started'"
    );
    $up->bind_param('ddiii', $lat, $lng, $finalDist, $aid, $boyId);
    $up->execute();
    $n = $up->affected_rows;
    $up->close();
    if ($n === 0) fail('Assignment not found or already delivered.', 404);

    $r = $db->prepare("SELECT delivered_at, duration_s, distance_m FROM Distributor_test_assignments WHERE id = ?");
    $r->bind_param('i', $aid);
    $r->execute();
    $row = $r->get_result()->fetch_assoc();
    $r->close();
    $dur  = (int)$row['duration_s'];
    $dist = (int)$row['distance_m'];

    $msg = "Order #{$a['order_number']} delivered by {$boy['name']}. Distance " . dt_fmt_distance($dist) . ", time " . dt_fmt_duration($dur) . '.';
    $oid = (int)$a['order_id'];
    $nn = $db->prepare("INSERT INTO notifications (user_id,type,message,related_id,is_read,created_at) VALUES (?,'retailer',?,?,0,NOW())");
    $nn->bind_param('isi', $retId, $msg, $oid);
    $nn->execute();
    $nn->close();

    ok([
        'assignment_id'   => $aid,
        'delivery_status' => 'Delivered',
        'delivered_at'    => $row['delivered_at'],
        'distance_m'      => $dist,
        'duration_s'      => $dur,
    ], 'Marked delivered.');
}

$status = trim($_GET['status'] ?? 'Assigned');
$where  = 'a.delivery_boy_id = ?';
$types  = 'i'; $params = [$boyId];
if (strtolower($status) === 'assigned') {
    $where .= " AND a.delivery_status IN ('Assigned','Started')";
} elseif (strtolower($status) !== 'all') {
    $where .= ' AND a.delivery_status = ?'; $types .= 's'; $params[] = $status;
}

$st = $db->prepare(
    "SELECT a.id AS assignment_id, a.delivery_status, a.assigned_at, a.started_at, a.delivered_at,
            a.distance_m, a.duration_s,
            IF(a.started_at IS NULL, 0, TIMESTAMPDIFF(SECOND, a.started_at, IFNULL(a.delivered_at, NOW()))) AS elapsed_s,
            o.id AS order_id, o.order_number, o.retailer_name, o.retailer_mobile,
            o.product_name, o.price, o.quantity, o.total_amount,
            o.address, o.latitude, o.longitude
     FROM Distributor_test_assignments a
     JOIN Retailer_test_orders o ON o.id = a.order_id
     WHERE $where
     ORDER BY a.id DESC"
);
$st->bind_param($types, ...$params);
$st->execute();
$rows = $st->get_result()->fetch_all(MYSQLI_ASSOC);
$st->close();

$orders = array_map(function ($r) {
    $hasGps = $r['latitude'] !== null && $r['longitude'] !== null;
    return [
        'assignment_id'   => (int)$r['assignment_id'],
        'order_id'        => (int)$r['order_id'],
        'order_number'    => $r['order_number'],
        'delivery_status' => $r['delivery_status'],
        'assigned_at'     => $r['assigned_at'],
        'started_at'      => $r['started_at'],
        'delivered_at'    => $r['delivered_at'],
        'distance_m'      => (int)$r['distance_m'],
        'duration_s'      => (int)$r['duration_s'],
        'elapsed_s'       => (int)$r['elapsed_s'],
        'retailer' => [
            'name'   => $r['retailer_name'],
            'mobile' => $r['retailer_mobile'],
        ],
        'delivery_address' => [
            'address'  => $r['address'],
            'latitude' => $hasGps ? (float)$r['latitude']  : null,
            'longitude'=> $hasGps ? (float)$r['longitude'] : null,
            'map_url'  => $hasGps
                ? 'https://www.google.com/maps/search/?api=1&query=' . $r['latitude'] . ',' . $r['longitude']
                : 'https://www.google.com/maps/search/?api=1&query=' . rawurlencode((string)$r['address']),
        ],
        'product' => [
            'name'         => $r['product_name'],
            'price'        => (float)$r['price'],
            'quantity'     => (int)$r['quantity'],
            'total_amount' => (float)$r['total_amount'],
        ],
    ];
}, $rows);

ok(['delivery_boy' => ['id' => $boyId, 'name' => $boy['name']], 'orders' => $orders], 'Assigned orders loaded.');
