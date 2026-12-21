<?php
/**
 * Ozie API — Distributor: Single Order Detail
 * GET v1/distributor/order-detail?order_id=42&type=retailer|po
 *
 * type=retailer (default) → retailer_orders table (approved / dispatched)
 * type=po                 → purchase_orders table  (pending PO review)
 *
 * Auth: Bearer (distributor / admin)
 */
if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }

$user = require_auth();
$db   = db();
$type_user = strtolower((string)($user['user_type'] ?? ''));
if (!in_array($type_user, ['distributor', 'admin'], true)) {
    fail('Access denied. Only distributor or admin allowed.', 403);
}

$order_id  = (int)($_GET['order_id'] ?? 0);
$view_type = strtolower(trim($_GET['type'] ?? 'retailer'));

if ($order_id <= 0) fail('order_id is required.', 422);

$safeDate = fn($d, $fmt = 'd M Y, h:i A') =>
    ($d && $d !== '0000-00-00 00:00:00' && ($ts = strtotime((string)$d)) > 0)
        ? date($fmt, $ts) : null;

$protocol = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https://' : 'http://';
$siteBase = $protocol . ($_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com') . '/';
$resolveUrl = fn($p) => (!empty($p) && !preg_match('#^https?://#i', $p))
                            ? $siteBase . ltrim($p, '/') : ($p ?? null);

// ════════════════════════════════════════════════════
//  TYPE = PO  (Purchase Order Review Detail)
// ════════════════════════════════════════════════════
if ($view_type === 'po') {
    $st = $db->prepare("
        SELECT po.*,
               COALESCE(r.name, u.name, 'Retailer') AS retailer_name,
               COALESCE(r.mobile, u.mobile, '')      AS retailer_mobile,
               COALESCE(r.city, '')                  AS retailer_city,
               COALESCE(r.address, '')               AS retailer_address
        FROM purchase_orders po
        LEFT JOIN retailer r ON r.user_id = po.retailer_id
        LEFT JOIN users u    ON u.id      = po.retailer_id
        WHERE po.id = ?
        LIMIT 1
    ");
    $st->bind_param('i', $order_id);
    $st->execute();
    $po = $st->get_result()->fetch_assoc();
    $st->close();
    if (!$po) fail('Purchase order not found.', 404);

    // Fetch line items
    $it = $db->prepare("
        SELECT poi.*,
               COALESCE(p.product_name, p.name, poi.product_name, 'Product') AS product_name,
               COALESCE(p.unit, 'unit')     AS unit,
               COALESCE(p.hsn_code, '')     AS hsn_code,
               COALESCE(p.gst_percent, 0)   AS gst_percent
        FROM purchase_order_items poi
        LEFT JOIN products p ON p.id = poi.product_id
        WHERE poi.po_id = ?
        ORDER BY poi.id ASC
    ");
    $it->bind_param('i', $order_id);
    $it->execute();
    $items_raw = $it->get_result()->fetch_all(MYSQLI_ASSOC);
    $it->close();

    $items = array_map(fn($r) => [
        'item_id'      => (int)$r['id'],
        'product_id'   => (int)$r['product_id'],
        'product_name' => $r['product_name'],
        'quantity'     => (int)$r['quantity'],
        'unit_price'   => (float)$r['unit_price'],
        'subtotal'     => round((float)$r['quantity'] * (float)$r['unit_price'], 2),
        'unit'         => $r['unit'],
        'hsn_code'     => $r['hsn_code'],
        'gst_percent'  => (float)$r['gst_percent'],
    ], $items_raw);

    ok([
        'type'            => 'po',
        'po_id'           => (int)$po['id'],
        'po_number'       => $po['po_number'],
        'po_status'       => $po['po_status'],
        'total_amount'    => (float)$po['total_amount'],
        'retailer' => [
            'id'      => (int)$po['retailer_id'],
            'name'    => $po['retailer_name'],
            'mobile'  => $po['retailer_mobile'],
            'city'    => $po['retailer_city'],
            'address' => $po['retailer_address'],
        ],
        'items'          => $items,
        'item_count'     => count($items),
        'created_at'     => $po['created_at'],
        'formatted_date' => $safeDate($po['created_at']),
        'notes'          => $po['notes'] ?? null,
    ], 'Purchase order detail loaded.');
}

// ════════════════════════════════════════════════════
//  TYPE = RETAILER ORDER (Approved / Dispatched)
// ════════════════════════════════════════════════════
$st = $db->prepare("
    SELECT ro.*,
           i.invoice_number  AS inv_number,
           i.payment_status  AS inv_payment_status,
           i.payment_method  AS inv_payment_method,
           i.due_date,
           i.pdf_path,
           i.created_at      AS invoice_date,
           COALESCE(u.name, ro.shipping_name, 'Retailer') AS retailer_name,
           COALESCE(u.mobile, '')                         AS retailer_mobile,
           COALESCE(s.name, '')                           AS salesman_name,
           COALESCE(s.mobile, '')                         AS salesman_mobile
    FROM retailer_orders ro
    LEFT JOIN invoices i  ON i.order_id  = ro.id
    LEFT JOIN users u     ON u.id        = ro.user_id
    LEFT JOIN salesman s  ON s.user_id   = ro.salesman_id
    WHERE ro.id = ?
    LIMIT 1
");
$st->bind_param('i', $order_id);
$st->execute();
$order = $st->get_result()->fetch_assoc();
$st->close();
if (!$order) fail('Order not found.', 404);

// Fetch order items
$it = $db->prepare("
    SELECT oi.*,
           COALESCE(p.product_name, p.name, oi.product_name, 'Product') AS product_name,
           COALESCE(p.unit, 'unit')   AS unit,
           COALESCE(p.hsn_code, '')   AS hsn_code,
           COALESCE(p.gst_percent, 0) AS gst_percent,
           COALESCE(p.image_url, p.image, '') AS product_image
    FROM order_items oi
    LEFT JOIN products p ON p.id = oi.product_id
    WHERE oi.order_id = ?
    ORDER BY oi.id ASC
");
$it->bind_param('i', $order_id);
$it->execute();
$items_raw = $it->get_result()->fetch_all(MYSQLI_ASSOC);
$it->close();

$items = array_map(fn($r) => [
    'item_id'       => (int)$r['id'],
    'product_id'    => (int)($r['product_id'] ?? 0),
    'product_name'  => $r['product_name'],
    'quantity'      => (int)$r['quantity'],
    'unit_price'    => (float)$r['unit_price'],
    'subtotal'      => round((float)$r['quantity'] * (float)$r['unit_price'], 2),
    'unit'          => $r['unit'],
    'hsn_code'      => $r['hsn_code'],
    'gst_percent'   => (float)$r['gst_percent'],
    'product_image' => $resolveUrl($r['product_image'] ?? null),
], $items_raw);

// Tracking timeline
$status    = $order['dispatch_status'] ?? null;
$inv_st    = $order['invoice_status']  ?? null;
$timeline  = [
    ['step' => 1, 'label' => 'Order Placed',  'done' => true,
     'date' => $safeDate($order['created_at'], 'd M Y')],
    ['step' => 2, 'label' => 'Approved',
     'done' => ($inv_st === 'Approved'),
     'date' => $inv_st === 'Approved' ? $safeDate($order['updated_at'] ?? $order['created_at'], 'd M Y') : null],
    ['step' => 3, 'label' => 'Dispatched',
     'done' => in_array($status, ['Dispatched','Received']),
     'date' => $safeDate($order['dispatched_at'] ?? null, 'd M Y')],
    ['step' => 4, 'label' => 'Delivered',
     'done' => ($status === 'Received'),
     'date' => $safeDate($order['received_at'] ?? null, 'd M Y')],
];

ok([
    'type'       => 'retailer',
    'order_id'   => (int)$order['id'],
    'invoice' => [
        'invoice_number' => $order['inv_number'] ?? $order['invoice_number'] ?? null,
        'invoice_status' => $inv_st,
        'payment_status' => $order['inv_payment_status'] ?? $order['payment_status'] ?? 'Pending',
        'payment_method' => $order['inv_payment_method'] ?? null,
        'due_date'       => $safeDate($order['due_date'] ?? null, 'd M Y'),
        'invoice_date'   => $safeDate($order['invoice_date'] ?? $order['created_at'], 'd M Y'),
        'pdf_url'        => $resolveUrl($order['pdf_path'] ?? null),
    ],
    'retailer' => [
        'name'    => $order['retailer_name'],
        'mobile'  => $order['retailer_mobile'],
        'city'    => $order['bill_city'] ?? $order['shipping_city'] ?? 'N/A',
        'address' => $order['bill_address'] ?? $order['shipping_address'] ?? null,
        'state'   => $order['bill_state'] ?? $order['shipping_state'] ?? null,
        'pincode' => $order['bill_pincode'] ?? $order['shipping_pincode'] ?? null,
    ],
    'salesman' => [
        'name'   => $order['salesman_name'] ?: null,
        'mobile' => $order['salesman_mobile'] ?: null,
    ],
    'financials' => [
        'subtotal'      => (float)($order['subtotal'] ?? $order['total'] ?? 0),
        'discount'      => (float)($order['discount'] ?? 0),
        'gst_amount'    => (float)($order['gst_amount'] ?? 0),
        'total_amount'  => (float)($order['total'] ?? 0),
    ],
    'shipping' => [
        'name'    => $order['shipping_name'] ?? null,
        'address' => $order['shipping_address'] ?? null,
        'city'    => $order['shipping_city'] ?? null,
        'state'   => $order['shipping_state'] ?? null,
        'pincode' => $order['shipping_pincode'] ?? null,
    ],
    'tracking' => [
        'dispatch_status' => $status,
        'dispatched_at'   => $safeDate($order['dispatched_at'] ?? null),
        'received_at'     => $safeDate($order['received_at'] ?? null),
        'tracking_number' => $order['tracking_no'] ?? $order['tracking_info'] ?? null,
        'timeline'        => $timeline,
    ],
    'items'      => $items,
    'item_count' => count($items),
    'notes'      => $order['notes'] ?? null,
    'order_date' => $safeDate($order['created_at']),
    'created_at' => $order['created_at'],
], 'Order detail loaded.');

