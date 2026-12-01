<?php
/**
 * Ozie API — Distributor Dispatch Order
 * Endpoint:
 *   GET  v1/distributor/dispatch-orders (List orders ready to be dispatched)
 *   POST v1/distributor/dispatch-orders (Mark order as dispatched + WhatsApp alert + in-app notification)
 *
 * Auth: Bearer (distributor / admin)
 */

if (!defined('OZIE_API')) {
    http_response_code(403);
    exit('Direct access not permitted.');
}

$user = require_auth();
$db   = db();
$type = strtolower((string)($user['user_type'] ?? ''));
if (!in_array($type, ['distributor', 'admin'], true)) {
    fail('Access denied. Only distributor or admin allowed.', 403);
}

$userId = (int)($user['id'] ?? $user['user_id'] ?? 0);

// ── Smartping WhatsApp Dispatch Notification Helper ─────────────────────────
function apiSendWhatsAppDispatchNotification($recipientPhone, $invoice_no, $order_id, $retailer_name, $carrier, $tracking_no, $eta, $pdf_path) {
    $phone_number_id = "1110960372111259";
    $api_key         = "174f2ae7-752c-11f1-894a-02c8a5e042bd";

    $recipientPhone = preg_replace('/[^0-9]/', '', (string)$recipientPhone);
    if (strlen($recipientPhone) == 10) {
        $recipientPhone = "91" . $recipientPhone;
    }

    $eta_formatted = !empty($eta) ? date('d M Y, h:i A', strtotime($eta)) : "N/A";

    $protocol   = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off' || ($_SERVER['SERVER_PORT'] ?? 0) == 443) ? "https://" : "http://";
    $domainName = $_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com';

    if ($pdf_path && !preg_match("~^(?:f|ht)tps?://~i", $pdf_path)) {
        $pdf_url = $protocol . $domainName . '/' . ltrim($pdf_path, '/');
    } else {
        $pdf_url = $pdf_path ? $pdf_path : '';
    }

    if (preg_match('/localhost|127\.0\.0\.1|192\.168\./i', $domainName)) {
        $pdf_url = "https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf";
    }

    $tracking_link    = "https://mayellandfraser.ozietechnologies.com";
    $distributor_name = "Distributor";

    $payload = [
        "messaging_product" => "whatsapp",
        "recipient_type"    => "individual",
        "to"                => $recipientPhone,
        "type"              => "template",
        "template"          => [
            "name"     => "order_dispatch",
            "language" => ["code" => "en"],
            "components" => [
                [
                    "type"       => "header",
                    "parameters" => [
                        [
                            "type"     => "document",
                            "document" => [
                                "link"     => $pdf_url,
                                "filename" => "Invoice_" . $invoice_no . ".pdf"
                            ]
                        ]
                    ]
                ],
                [
                    "type"       => "body",
                    "parameters" => [
                        ["type" => "text", "text" => (string)$retailer_name],
                        ["type" => "text", "text" => (string)$order_id],
                        ["type" => "text", "text" => (string)$invoice_no],
                        ["type" => "text", "text" => (string)$carrier],
                        ["type" => "text", "text" => (string)$tracking_no],
                        ["type" => "text", "text" => (string)$eta_formatted],
                        ["type" => "text", "text" => (string)$tracking_link],
                        ["type" => "text", "text" => (string)$distributor_name]
                    ]
                ]
            ]
        ]
    ];

    $url = "https://partnersv1.pinbot.ai/v3/" . $phone_number_id . "/messages";
    $ch = curl_init($url);
    curl_setopt($ch, CURLOPT_HTTPHEADER, [
        "apikey: " . $api_key,
        "Content-Type: application/json"
    ]);
    curl_setopt($ch, CURLOPT_POST, true);
    curl_setopt($ch, CURLOPT_POSTFIELDS, json_encode($payload));
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_SSL_VERIFYPEER, true);

    $response = curl_exec($ch);
    $http_code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    $err = curl_error($ch);
    curl_close($ch);

    return json_decode($response, true);
}

// ── GET INVOICE PDF PATH HELPER ──────────────────────────────────────────────
function apiGetInvoicePDFPath($db, $order_id) {
    $st = $db->prepare("SELECT pdf_path FROM invoices WHERE order_id = ? LIMIT 1");
    $st->bind_param('i', $order_id);
    $st->execute();
    $res = $st->get_result()->fetch_assoc();
    $st->close();
    return $res['pdf_path'] ?? null;
}

// ════════════════════════════════════════════════════════════════════════════
// 1. POST: MARK ORDER AS DISPATCHED
// ════════════════════════════════════════════════════════════════════════════
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $body = [];
    $raw  = file_get_contents('php://input');
    if (!empty($raw)) {
        $json = json_decode($raw, true);
        if (is_array($json)) $body = $json;
    }
    $body = array_merge($_POST, $body);

    $order_id  = (int)($body['order_id'] ?? 0);
    $warehouse = trim((string)($body['warehouse'] ?? ''));
    $carrier   = trim((string)($body['carrier'] ?? ''));
    $tracking  = trim((string)($body['tracking_no'] ?? ($body['tracking'] ?? '')));
    $eta       = trim((string)($body['eta'] ?? ''));

    if ($order_id <= 0) {
        fail('Valid order_id is required.', 422);
    }
    if ($carrier === '') {
        fail('Carrier / Courier service name is required.', 422);
    }
    if ($tracking === '') {
        fail('Tracking number is required.', 422);
    }

    // Verify order is approved & pending dispatch
    $st = $db->prepare("SELECT id, user_id, invoice_number, dispatch_status, invoice_status FROM retailer_orders WHERE id = ? LIMIT 1");
    $st->bind_param('i', $order_id);
    $st->execute();
    $order = $st->get_result()->fetch_assoc();
    $st->close();

    if (!$order) {
        fail('Order not found.', 404);
    }
    if (in_array($order['dispatch_status'], ['Dispatched', 'Received'], true)) {
        fail('This order has already been marked as ' . $order['dispatch_status'] . '.', 409);
    }

    $actual_pdf_path = apiGetInvoicePDFPath($db, $order_id);
    $invoice_name    = $actual_pdf_path ? basename($actual_pdf_path) : '';

    $upd = $db->prepare("UPDATE retailer_orders SET 
        dispatch_status = 'Dispatched',
        warehouse       = ?,
        carrier         = ?,
        tracking_no     = ?,
        eta             = ?,
        dispatched_at   = NOW(),
        invoice_file    = ?
        WHERE id = ?");
    $upd->bind_param('sssssi', $warehouse, $carrier, $tracking, $eta, $invoice_name, $order_id);
    $success = $upd->execute();
    $upd->close();

    if (!$success) {
        fail('Failed to update order dispatch status in database.', 500);
    }

    // Fetch retailer mobile & name for WhatsApp notification
    $ret_user_id     = (int)$order['user_id'];
    $inv_no          = !empty($order['invoice_number']) ? $order['invoice_number'] : ('ORD-' . $order_id);
    $retailer_mobile = "";
    $retailer_name   = "Retailer";

    $ret_q = $db->prepare("SELECT name, mobile FROM retailer WHERE user_id = ? LIMIT 1");
    $ret_q->bind_param('i', $ret_user_id);
    $ret_q->execute();
    $ret_data = $ret_q->get_result()->fetch_assoc();
    $ret_q->close();

    if ($ret_data) {
        $retailer_mobile = $ret_data['mobile'] ?? '';
        $retailer_name   = !empty($ret_data['name']) ? $ret_data['name'] : 'Retailer';
    }

    // In-app notification
    $notif_message = "Your Order #$inv_no has been dispatched via $carrier (Tracking: $tracking).";
    
    // Check paper schemes attached
    $sch = $db->prepare("SELECT id FROM scheme_celebrations WHERE order_id = ? AND status = 'completed' LIMIT 1");
    $sch->bind_param('i', $order_id);
    $sch->execute();
    if ($sch->get_result()->num_rows > 0) {
        $notif_message .= " Your paper scheme rewards are attached and included with this shipment.";
    }
    $sch->close();

    $ins_notif = $db->prepare("INSERT INTO notifications (user_id, type, message, related_id, is_read, created_at) VALUES (?, 'retailer', ?, ?, 0, NOW())");
    $ins_notif->bind_param('isi', $ret_user_id, $notif_message, $order_id);
    $ins_notif->execute();
    $ins_notif->close();

    // Trigger WhatsApp via Smartping
    $whatsapp_sent = false;
    $whatsapp_res  = null;
    if (!empty($retailer_mobile)) {
        $whatsapp_res  = apiSendWhatsAppDispatchNotification($retailer_mobile, $inv_no, $order_id, $retailer_name, $carrier, $tracking, $eta, $actual_pdf_path);
        $whatsapp_sent = isset($whatsapp_res['messages']) || !isset($whatsapp_res['error']);
    }

    ok([
        'order_id'        => $order_id,
        'invoice_number'  => $inv_no,
        'dispatch_status' => 'Dispatched',
        'warehouse'       => $warehouse,
        'carrier'         => $carrier,
        'tracking_no'     => $tracking,
        'eta'             => $eta,
        'dispatched_at'   => date('c'),
        'whatsapp_sent'   => $whatsapp_sent,
        'notification'    => $notif_message
    ], 'Order dispatched successfully.');
}

// ════════════════════════════════════════════════════════════════════════════
// 2. GET: LIST ORDERS READY FOR DISPATCH
// ════════════════════════════════════════════════════════════════════════════
$search = trim($_GET['search'] ?? '');
$limit  = min(100, max(1, (int)($_GET['limit'] ?? 15)));
$page   = max(1, (int)($_GET['page'] ?? 1));
$offset = ($page - 1) * $limit;

$where = [
    "ro.invoice_status = 'Approved'",
    "(ro.dispatch_status IS NULL OR ro.dispatch_status = 'Pending' OR ro.dispatch_status = '')"
];
$params = [];
$types  = '';

if ($search !== '') {
    $like    = "%$search%";
    $where[] = "(ro.invoice_number LIKE ? OR ro.shipping_name LIKE ? OR ro.bill_city LIKE ?)";
    array_push($params, $like, $like, $like);
    $types  .= 'sss';
}

$whereSQL = 'WHERE ' . implode(' AND ', $where);

// Count
$cnt_q = $db->prepare("SELECT COUNT(*) AS total 
                       FROM retailer_orders ro 
                       LEFT JOIN invoices i ON ro.id = i.order_id 
                       $whereSQL");
if (!empty($params)) {
    $cnt_q->bind_param($types, ...$params);
}
$cnt_q->execute();
$total_items = (int)($cnt_q->get_result()->fetch_assoc()['total'] ?? 0);
$cnt_q->close();
$total_pages = max(1, (int)ceil($total_items / $limit));

// Fetch
$fetch_types  = $types . 'ii';
$fetch_params = array_merge($params, [$offset, $limit]);

$st = $db->prepare("
    SELECT ro.id, ro.invoice_number, ro.total, ro.created_at,
           ro.shipping_name, ro.shipping_city, ro.bill_city,
           i.payment_status, i.payment_method, i.pdf_path, i.created_at AS invoice_date
    FROM retailer_orders ro
    LEFT JOIN invoices i ON ro.id = i.order_id
    $whereSQL
    ORDER BY ro.created_at DESC
    LIMIT ?, ?
");
$st->bind_param($fetch_types, ...$fetch_params);
$st->execute();
$rows = $st->get_result()->fetch_all(MYSQLI_ASSOC);
$st->close();

$protocol   = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https://' : 'http://';
$siteBase   = $protocol . ($_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com') . '/';
$resolveUrl = fn($p) => (!empty($p) && !preg_match('#^https?://#i', $p)) ? $siteBase . ltrim($p, '/') : ($p ?? null);

$orders = array_map(function($r) use ($resolveUrl) {
    return [
        'order_id'       => (int)$r['id'],
        'invoice_number' => $r['invoice_number'] ?: ('ORD-' . $r['id']),
        'retailer_name'  => $r['shipping_name'] ?? 'Retailer',
        'city'           => $r['shipping_city'] ?: ($r['bill_city'] ?? 'N/A'),
        'total_amount'   => (float)$r['total'],
        'payment_status' => $r['payment_status'] ?? 'Pending',
        'payment_method' => $r['payment_method'] ?? null,
        'invoice_pdf'    => $resolveUrl($r['pdf_path'] ?? null),
        'created_at'     => $r['created_at'],
        'formatted_date' => date('d M Y, h:i A', strtotime($r['created_at']))
    ];
}, $rows);

ok([
    'summary' => [
        'total_ready_for_dispatch' => $total_items
    ],
    'pagination' => [
        'current_page' => $page,
        'limit'        => $limit,
        'total_items'  => $total_items,
        'total_pages'  => $total_pages,
        'has_next'     => ($page < $total_pages),
        'has_prev'     => ($page > 1)
    ],
    'orders' => $orders
], 'Orders ready for dispatch loaded.');

