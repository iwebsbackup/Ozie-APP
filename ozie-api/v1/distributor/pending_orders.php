<?php
/**
 * Ozie API — Distributor: Pending Purchase Orders (PO Review Queue)
 * GET  v1/distributor/pending-orders
 *      ?page=1&limit=15&search=&start_date=&end_date=
 * POST v1/distributor/pending-orders
 *      { "po_id": 5, "action": "approve"|"reject" }
 *
 * Auth: Bearer (distributor / admin)
 */
if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }

$user = require_auth();
$db   = db();
$type = strtolower((string)($user['user_type'] ?? ''));
if (!in_array($type, ['distributor', 'admin'], true)) {
    fail('Access denied. Only distributor or admin allowed.', 403);
}

$dist_user_id = (int)($user['id'] ?? $user['user_id'] ?? 0);

// ── Helpers ────────────────────────────────────────────────────────────────
$safeDate = fn($d, $fmt = 'd M Y, h:i A') =>
    ($d && $d !== '0000-00-00 00:00:00' && ($ts = strtotime($d)) > 0)
        ? date($fmt, $ts) : null;

// ── POST: Approve / Reject a PO ───────────────────────────────────────────
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $body = [];
    $raw  = file_get_contents('php://input');
    if (!empty($raw)) {
        $json = json_decode($raw, true);
        if (is_array($json)) $body = $json;
    }
    $body   = array_merge($_POST, $body);
    $po_id  = (int)($body['po_id'] ?? 0);
    $action = strtolower(trim($body['action'] ?? ''));

    if ($po_id <= 0)                              fail('po_id is required.',              422);
    if (!in_array($action, ['approve','reject']))  fail('action must be approve or reject.', 422);

    // Verify PO exists and belongs to this distributor
    $st = $db->prepare("SELECT po.id, po.order_id, po.retailer_id, po.po_number,
                                po.po_status, d.name AS dist_name
                         FROM purchase_orders po
                         LEFT JOIN distributor d ON d.user_id = ?
                         WHERE po.id = ?
                         LIMIT 1");
    $st->bind_param('ii', $dist_user_id, $po_id);
    $st->execute();
    $po = $st->get_result()->fetch_assoc();
    $st->close();
    if (!$po) fail('Purchase order not found.', 404);
    if ($po['po_status'] !== 'pending') fail('This PO has already been ' . $po['po_status'] . '.', 409);

    $new_status = ($action === 'approve') ? 'approved' : 'rejected';
    $upd = $db->prepare("UPDATE purchase_orders SET po_status = ? WHERE id = ?");
    $upd->bind_param('si', $new_status, $po_id);
    $upd->execute();
    $upd->close();

    $po_num    = $po['po_number'];
    $dist_name = $po['dist_name'] ?? 'A Distributor';
    $order_id  = (int)$po['order_id'];
    $ret_id    = (int)$po['retailer_id'];

    if ($action === 'approve') {
        // Also update linked retailer_orders to Approved
        if ($order_id > 0) {
            $upd_ro = $db->prepare("UPDATE retailer_orders SET invoice_status = 'Approved', updated_at = NOW() WHERE id = ?");
            $upd_ro->bind_param('i', $order_id);
            $upd_ro->execute();
            $upd_ro->close();
        }

        // Notify Manufacturer (user_id = 0)
        $msg_mfg = "$dist_name approved PO #$po_num.";
        $chk = $db->prepare("SELECT id FROM notifications WHERE user_id = 0 AND type = 'manufacturer'
                              AND related_id = ? AND created_at > DATE_SUB(NOW(), INTERVAL 10 SECOND)");
        $chk->bind_param('i', $order_id); $chk->execute();
        if ($chk->get_result()->num_rows == 0) {
            $n = $db->prepare("INSERT INTO notifications (user_id,type,message,related_id,is_read,created_at)
                                VALUES (0,'manufacturer',?,?,0,NOW())");
            $n->bind_param('si', $msg_mfg, $order_id); $n->execute(); $n->close();
        }
        $chk->close();

        // Notify Retailer
        $msg_ret = "$dist_name approved your PO #$po_num.";
        $chk2 = $db->prepare("SELECT id FROM notifications WHERE user_id = ? AND type = 'retailer'
                               AND related_id = ? AND created_at > DATE_SUB(NOW(), INTERVAL 10 SECOND)");
        $chk2->bind_param('ii', $ret_id, $order_id); $chk2->execute();
        if ($chk2->get_result()->num_rows == 0) {
            $n2 = $db->prepare("INSERT INTO notifications (user_id,type,message,related_id,is_read,created_at)
                                 VALUES (?,'retailer',?,?,0,NOW())");
            $n2->bind_param('isi', $ret_id, $msg_ret, $order_id); $n2->execute(); $n2->close();
        }
        $chk2->close();
    } else {
        // Notify Retailer of rejection
        $msg_rej = "$dist_name has REJECTED Purchase Order #$po_num.";
        $n3 = $db->prepare("INSERT INTO notifications (user_id,type,message,related_id,is_read,created_at)
                             VALUES (?,'retailer',?,?,0,NOW())");
        $n3->bind_param('isi', $ret_id, $msg_rej, $order_id); $n3->execute(); $n3->close();
    }

    ok([
        'po_id'      => $po_id,
        'po_number'  => $po_num,
        'new_status' => $new_status,
        'action'     => $action,
    ], 'Purchase order ' . $new_status . ' successfully.');
}

// ── GET: List Pending POs ─────────────────────────────────────────────────
$search     = trim($_GET['search'] ?? '');
$start_date = trim($_GET['start_date'] ?? '');
$end_date   = trim($_GET['end_date'] ?? '');
$limit      = min(100, max(1, (int)($_GET['limit'] ?? 15)));
$page       = max(1, (int)($_GET['page'] ?? 1));
$offset     = ($page - 1) * $limit;

$where  = ["po.po_status = 'pending'"];
$params = [];
$types  = '';

if ($search !== '') {
    $where[]  = "(po.po_number LIKE ? OR r.name LIKE ? OR r.mobile LIKE ?)";
    $like     = "%$search%";
    $params   = array_merge($params, [$like, $like, $like]);
    $types   .= 'sss';
}
if ($start_date !== '') { $where[] = "DATE(po.created_at) >= ?"; $params[] = $start_date; $types .= 's'; }
if ($end_date   !== '') { $where[] = "DATE(po.created_at) <= ?"; $params[] = $end_date;   $types .= 's'; }

$whereSQL = 'WHERE ' . implode(' AND ', $where);

$base_sql = "FROM purchase_orders po
             LEFT JOIN retailer r ON r.user_id = po.retailer_id
             LEFT JOIN users u    ON u.id       = po.retailer_id
             $whereSQL";

// Count
$cnt = $db->prepare("SELECT COUNT(*) AS total $base_sql");
if (!empty($params)) { $cnt->bind_param($types, ...$params); }
$cnt->execute();
$total_items = (int)($cnt->get_result()->fetch_assoc()['total'] ?? 0);
$cnt->close();
$total_pages = max(1, (int)ceil($total_items / $limit));

// Fetch
$st = $db->prepare("
    SELECT po.id, po.po_number, po.po_status, po.total_amount, po.created_at,
           po.order_id, po.retailer_id,
           COALESCE(r.name, u.name, 'Retailer') AS retailer_name,
           COALESCE(r.mobile, u.mobile, '')      AS retailer_mobile,
           COALESCE(r.city, '')                  AS retailer_city,
           (SELECT COUNT(*) FROM purchase_order_items WHERE po_id = po.id) AS item_count
    $base_sql
    ORDER BY po.created_at DESC
    LIMIT ?, ?
");
$fetch_types = $types . 'ii';
$fetch_params = array_merge($params, [$offset, $limit]);
$st->bind_param($fetch_types, ...$fetch_params);
$st->execute();
$rows = $st->get_result()->fetch_all(MYSQLI_ASSOC);
$st->close();

$orders = array_map(fn($row) => [
    'po_id'           => (int)$row['id'],
    'po_number'       => $row['po_number'],
    'status'          => $row['po_status'],
    'total_amount'    => (float)$row['total_amount'],
    'item_count'      => (int)$row['item_count'],
    'retailer_name'   => $row['retailer_name'],
    'retailer_mobile' => $row['retailer_mobile'],
    'retailer_city'   => $row['retailer_city'],
    'created_at'      => $row['created_at'],
    'formatted_date'  => $safeDate($row['created_at']),
    'order_id'        => (int)$row['order_id'],
    'retailer_id'     => (int)$row['retailer_id'],
], $rows);

ok([
    'summary' => [
        'total_pending' => $total_items,
    ],
    'filters' => [
        'search'     => $search,
        'start_date' => $start_date,
        'end_date'   => $end_date,
    ],
    'pagination' => [
        'current_page' => $page,
        'limit'        => $limit,
        'total_items'  => $total_items,
        'total_pages'  => $total_pages,
        'has_next'     => ($page < $total_pages),
        'has_prev'     => ($page > 1),
    ],
    'orders' => $orders,
], 'Pending purchase orders loaded.');

