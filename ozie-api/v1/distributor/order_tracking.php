<?php
/**
 * Ozie API — Distributor: Approved & Dispatched Orders (Order Tracking)
 * GET v1/distributor/order-tracking
 *     ?tab=approved|dispatched|all
 *     &page=1&limit=15&search=&start_date=&end_date=
 *
 * Auth: Bearer (distributor / admin)
 *
 * Tabs:
 *   approved   → invoice_status = 'Approved', dispatch_status IS NULL / not Dispatched
 *   dispatched → dispatch_status IN ('Dispatched','Received')
 *   all        → both above combined (default)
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
    ($d && $d !== '0000-00-00 00:00:00' && ($ts = strtotime((string)$d)) > 0)
        ? date($fmt, $ts) : null;

$protocol    = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https://' : 'http://';
$siteBase    = $protocol . ($_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com') . '/';
$resolveUrl  = fn($p) => (!empty($p) && !preg_match('#^https?://#i', $p))
                            ? $siteBase . ltrim($p, '/') : ($p ?? null);

// ── Params ────────────────────────────────────────────────────────────────
$tab        = trim($_GET['tab'] ?? 'all');   // approved | dispatched | all
$search     = trim($_GET['search'] ?? '');
$start_date = trim($_GET['start_date'] ?? '');
$end_date   = trim($_GET['end_date'] ?? '');
$limit      = min(100, max(1, (int)($_GET['limit'] ?? 15)));
$page       = max(1, (int)($_GET['page'] ?? 1));
$offset     = ($page - 1) * $limit;

// ── WHERE Clause Builder ──────────────────────────────────────────────────
$where  = [];
$params = [];
$types  = '';

// Tab filter
if ($tab === 'approved') {
    $where[] = "ro.invoice_status = 'Approved'";
    $where[] = "(ro.dispatch_status IS NULL OR ro.dispatch_status NOT IN ('Dispatched','Received'))";
} elseif ($tab === 'dispatched') {
    $where[] = "ro.dispatch_status IN ('Dispatched','Received')";
} else {
    // all: approved or dispatched
    $where[] = "(ro.invoice_status = 'Approved' OR ro.dispatch_status IN ('Dispatched','Received'))";
}

// Search
if ($search !== '') {
    $like    = "%$search%";
    $where[] = "(ro.invoice_number LIKE ? OR ro.shipping_name LIKE ? OR ro.bill_city LIKE ?)";
    array_push($params, $like, $like, $like);
    $types  .= 'sss';
}

// Date range
if ($start_date !== '') { $where[] = "DATE(ro.created_at) >= ?"; $params[] = $start_date; $types .= 's'; }
if ($end_date   !== '') { $where[] = "DATE(ro.created_at) <= ?"; $params[] = $end_date;   $types .= 's'; }

$whereSQL = $where ? 'WHERE ' . implode(' AND ', $where) : '';

// ── Tab-wise global counts ─────────────────────────────────────────────────
$cnt_approved = (int)($db->query("SELECT COUNT(*) AS t FROM retailer_orders ro
    WHERE ro.invoice_status = 'Approved'
      AND (ro.dispatch_status IS NULL OR ro.dispatch_status NOT IN ('Dispatched','Received'))")
    ->fetch_assoc()['t'] ?? 0);

$cnt_dispatched = (int)($db->query("SELECT COUNT(*) AS t FROM retailer_orders ro
    WHERE ro.dispatch_status IN ('Dispatched','Received')")
    ->fetch_assoc()['t'] ?? 0);

// ── Count for current tab ─────────────────────────────────────────────────
$cnt_st = $db->prepare("SELECT COUNT(*) AS total FROM retailer_orders ro $whereSQL");
if (!empty($params)) { $cnt_st->bind_param($types, ...$params); }
$cnt_st->execute();
$total_items = (int)($cnt_st->get_result()->fetch_assoc()['total'] ?? 0);
$cnt_st->close();
$total_pages = max(1, (int)ceil($total_items / $limit));

// ── Fetch Orders ──────────────────────────────────────────────────────────
$fetch_types  = $types . 'ii';
$fetch_params = array_merge($params, [$offset, $limit]);

$st = $db->prepare("
    SELECT ro.id,
           ro.invoice_number,
           ro.total,
           ro.invoice_status,
           ro.dispatch_status,
           ro.payment_status,
           ro.created_at,
           ro.dispatched_at,
           ro.shipping_name,
           ro.bill_city,
           ro.salesman_id,
           i.pdf_path,
           i.payment_method,
           COALESCE(u.name, ro.shipping_name, 'Retailer')  AS retailer_name,
           COALESCE(s.name, '')                             AS salesman_name
    FROM retailer_orders ro
    LEFT JOIN invoices i  ON i.order_id   = ro.id
    LEFT JOIN users u     ON u.id         = ro.user_id
    LEFT JOIN salesman s  ON s.user_id    = ro.salesman_id
    $whereSQL
    ORDER BY ro.created_at DESC
    LIMIT ?, ?
");
$st->bind_param($fetch_types, ...$fetch_params);
$st->execute();
$rows = $st->get_result()->fetch_all(MYSQLI_ASSOC);
$st->close();

// ── Format ────────────────────────────────────────────────────────────────
$orders = array_map(function ($row) use ($safeDate, $resolveUrl) {
    $oid     = (int)$row['id'];
    $status  = $row['dispatch_status'] ?? null;
    $inv_num = !empty($row['invoice_number']) ? $row['invoice_number'] : 'ORD-' . $oid;

    // Payment badge
    $pst = $row['payment_status'] ?? 'Pending';
    $pbadge = match(true) {
        str_contains(strtolower($pst), 'paid') && !str_contains(strtolower($pst), 'partial') => ['label' => 'Paid',    'color' => 'success'],
        str_contains(strtolower($pst), 'partial')                                             => ['label' => 'Partial', 'color' => 'primary'],
        default                                                                                => ['label' => 'Pending', 'color' => 'warning'],
    };

    // Tracking stage
    $stage = match(true) {
        $status === 'Received'   => ['step' => 4, 'label' => 'Delivered'],
        $status === 'Dispatched' => ['step' => 3, 'label' => 'Dispatched'],
        $row['invoice_status'] === 'Approved' => ['step' => 2, 'label' => 'Processing'],
        default                  => ['step' => 1, 'label' => 'Pending'],
    };

    return [
        'order_id'        => $oid,
        'invoice_number'  => $inv_num,
        'retailer_name'   => $row['retailer_name'],
        'salesman_name'   => $row['salesman_name'] ?: null,
        'city'            => $row['bill_city'] ?? 'N/A',
        'total_amount'    => (float)$row['total'],
        'invoice_status'  => $row['invoice_status'],
        'dispatch_status' => $status,
        'payment_status'  => $pst,
        'payment_badge'   => $pbadge,
        'tracking_stage'  => $stage,
        'invoice_pdf_url' => $resolveUrl($row['pdf_path'] ?? null),
        'payment_method'  => $row['payment_method'] ?? null,
        'order_date'      => $safeDate($row['created_at']),
        'dispatch_date'   => $safeDate($row['dispatched_at'] ?? null, 'd M Y'),
        'created_at'      => $row['created_at'],
        'dispatched_at'   => $row['dispatched_at'] ?? null,
    ];
}, $rows);

ok([
    'tab'    => $tab,
    'counts' => [
        'approved'   => $cnt_approved,
        'dispatched' => $cnt_dispatched,
        'all'        => $cnt_approved + $cnt_dispatched,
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
], 'Order tracking loaded.');

