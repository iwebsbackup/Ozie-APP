<?php
/**
 * Ozie API — Distributor Dashboard
 * GET /ozie-api/index.php?route=v1/dashboard/distributor
 * Auth: Bearer token belonging to a distributor account.
 */

if (!defined('OZIE_API')) {
    fail('Direct access is not permitted.', 403);
}

$user = require_auth();
$userId = (int)($user['id'] ?? 0);
$userType = strtolower(trim((string)($user['user_type'] ?? '')));

if ($userId <= 0) {
    fail('Invalid authenticated user.', 401);
}
if ($userType !== 'distributor') {
    fail('This endpoint is available to distributor accounts only.', 403);
}

$db = db();

/** Execute a prepared query and return all rows. */
function ozie_distributor_dashboard_all(mysqli $db, string $sql, array $params = []): array
{
    $stmt = $db->prepare($sql);
    if (!$stmt) {
        throw new RuntimeException('Unable to prepare distributor dashboard query.');
    }

    if ($params) {
        $types = str_repeat('i', count($params));
        $bind = [&$types];
        foreach ($params as $key => &$value) {
            $bind[] = &$value;
        }
        unset($value);
        call_user_func_array([$stmt, 'bind_param'], $bind);
    }

    $stmt->execute();
    $result = $stmt->get_result();
    $rows = $result ? ($result->fetch_all(MYSQLI_ASSOC) ?: []) : [];
    $stmt->close();
    return $rows;
}

/** Execute a prepared query and return one row. */
function ozie_distributor_dashboard_one(mysqli $db, string $sql, array $params = []): array
{
    $rows = ozie_distributor_dashboard_all($db, $sql, $params);
    return $rows[0] ?? [];
}

/** Check optional mapping table without assuming it exists in older installations. */
$mappingTableExists = false;
$tableCheck = $db->query("SHOW TABLES LIKE 'retailer_distributor_mapping'");
if ($tableCheck instanceof mysqli_result) {
    $mappingTableExists = $tableCheck->num_rows > 0;
    $tableCheck->free();
}

$dist = ozie_distributor_dashboard_one(
    $db,
    "SELECT id, user_id, name, status, city, state FROM distributor WHERE user_id = ? LIMIT 1",
    [$userId]
);

if (!$dist) {
    fail('Distributor profile was not found for this account.', 404);
}
if (strtolower((string)($dist['status'] ?? 'active')) === 'inactive') {
    fail('This distributor account is inactive.', 403);
}

$distributorId = (int)$dist['id'];
$distributorName = trim((string)($dist['name'] ?? '')) ?: (string)($user['name'] ?? 'Distributor');

/**
 * The live schema has two distributor references in older records:
 * - purchase_orders.distributor_id is commonly the distributor login users.id;
 * - retailer.distributor_id commonly stores distributor.id.
 * Accept both forms, and also the legacy retailer_distributor_mapping table
 * where it exists. Every query below remains scoped to this authenticated distributor.
 */
function ozie_distributor_dashboard_order_scope(string $orderAlias, bool $mappingExists): string
{
    $parts = [
        "EXISTS (
            SELECT 1 FROM purchase_orders po_scope
            WHERE po_scope.order_id = {$orderAlias}.id
              AND po_scope.distributor_id IN (?, ?)
        )",
        "EXISTS (
            SELECT 1 FROM retailer r_scope
            WHERE (r_scope.user_id = {$orderAlias}.user_id OR r_scope.id = {$orderAlias}.user_id)
              AND r_scope.distributor_id IN (?, ?)
        )"
    ];

    if ($mappingExists) {
        $parts[] = "EXISTS (
            SELECT 1
            FROM retailer r_map_scope
            INNER JOIN retailer_distributor_mapping rdm_scope
                ON (rdm_scope.retailer_id = r_map_scope.user_id OR rdm_scope.retailer_id = r_map_scope.id)
            WHERE (r_map_scope.user_id = {$orderAlias}.user_id OR r_map_scope.id = {$orderAlias}.user_id)
              AND rdm_scope.distributor_id IN (?, ?)
              AND LOWER(COALESCE(rdm_scope.status, 'active')) = 'active'
        )";
    }

    return '(' . implode(' OR ', $parts) . ')';
}

function ozie_distributor_dashboard_invoice_scope(bool $mappingExists): string
{
    $parts = [
        "EXISTS (
            SELECT 1 FROM purchase_orders po_invoice_scope
            WHERE po_invoice_scope.order_id = i.order_id
              AND po_invoice_scope.distributor_id IN (?, ?)
        )",
        "EXISTS (
            SELECT 1 FROM retailer r_invoice_scope
            WHERE (r_invoice_scope.user_id = i.retailer_id OR r_invoice_scope.id = i.retailer_id)
              AND r_invoice_scope.distributor_id IN (?, ?)
        )"
    ];

    if ($mappingExists) {
        $parts[] = "EXISTS (
            SELECT 1
            FROM retailer r_invoice_map_scope
            INNER JOIN retailer_distributor_mapping rdim_scope
                ON (rdim_scope.retailer_id = r_invoice_map_scope.user_id OR rdim_scope.retailer_id = r_invoice_map_scope.id)
            WHERE (r_invoice_map_scope.user_id = i.retailer_id OR r_invoice_map_scope.id = i.retailer_id)
              AND rdim_scope.distributor_id IN (?, ?)
              AND LOWER(COALESCE(rdim_scope.status, 'active')) = 'active'
        )";
    }

    return '(' . implode(' OR ', $parts) . ')';
}

$scopeOrderSql = ozie_distributor_dashboard_order_scope('ro', $mappingTableExists);
$scopeOrderParams = [$userId, $distributorId, $distributorId, $userId];
if ($mappingTableExists) {
    $scopeOrderParams[] = $userId;
    $scopeOrderParams[] = $distributorId;
}

$scopeInvoiceSql = ozie_distributor_dashboard_invoice_scope($mappingTableExists);
$scopeInvoiceParams = [$userId, $distributorId, $distributorId, $userId];
if ($mappingTableExists) {
    $scopeInvoiceParams[] = $userId;
    $scopeInvoiceParams[] = $distributorId;
}

$todayStats = ozie_distributor_dashboard_one(
    $db,
    "SELECT
        SUM(CASE WHEN ro.invoice_date >= CURDATE() AND ro.invoice_date < CURDATE() + INTERVAL 1 DAY
                      AND ro.invoice_status = 'Approved' AND LOWER(COALESCE(ro.payment_status,'')) <> 'cancelled'
                 THEN 1 ELSE 0 END) AS today_orders,
        SUM(CASE WHEN ro.invoice_date >= CURDATE() AND ro.invoice_date < CURDATE() + INTERVAL 1 DAY
                      AND ro.invoice_status = 'Approved' AND LOWER(COALESCE(ro.payment_status,'')) <> 'cancelled'
                 THEN ro.total ELSE 0 END) AS today_order_value,
        SUM(CASE WHEN ro.invoice_status = 'Dispatched' OR ro.dispatch_status = 'Dispatched' THEN 1 ELSE 0 END) AS dispatch_count,
        SUM(CASE WHEN ro.invoice_status = 'Draft' THEN 1 ELSE 0 END) AS pending_drafts
     FROM retailer_orders ro
     WHERE {$scopeOrderSql}",
    $scopeOrderParams
);

$outstandingExpr = "CASE
    WHEN COALESCE(i.due_amount, 0) > 0 THEN i.due_amount
    WHEN COALESCE(i.paid_amount, 0) > 0 THEN GREATEST(COALESCE(i.subtotal, 0) - i.paid_amount, 0)
    ELSE COALESCE(i.subtotal, 0)
END";

$pendingSummary = ozie_distributor_dashboard_one(
    $db,
    "SELECT COUNT(*) AS pending_count, COALESCE(SUM({$outstandingExpr}), 0) AS pending_amount
     FROM invoices i
     WHERE LOWER(COALESCE(i.payment_status, '')) IN ('pending', 'due')
       AND LOWER(COALESCE(i.payment_status, '')) <> 'cancelled'
       AND {$scopeInvoiceSql}",
    $scopeInvoiceParams
);

$limit = isset($_GET['limit']) ? (int)$_GET['limit'] : 5;
$limit = max(1, min(20, $limit));

$latestSql = "SELECT
        ro.id AS order_id,
        ro.id,
        COALESCE(NULLIF(ro.invoice_number, ''), CONCAT('ORD-', ro.id)) AS order_number,
        ro.invoice_number,
        ro.total,
        ro.invoice_status,
        ro.payment_status,
        ro.payment_method,
        ro.created_at,
        ro.invoice_date,
        COALESCE(NULLIF(r.shop_name, ''), NULLIF(r.name, ''), NULLIF(ro.shipping_name, ''), CONCAT('Retailer #', ro.user_id)) AS retailer_name,
        COALESCE(NULLIF(r.city, ''), NULLIF(ro.shipping_city, ''), NULLIF(ro.bill_city, '')) AS city,
        COALESCE(NULLIF(r.mobile, ''), ro.shipping_contact, ro.bill_contactnumber) AS retailer_mobile,
        (SELECT px.po_number
           FROM purchase_orders px
          WHERE px.order_id = ro.id AND px.distributor_id IN (?, ?)
          ORDER BY px.id DESC LIMIT 1) AS po_number
     FROM retailer_orders ro
     LEFT JOIN retailer r ON r.user_id = ro.user_id
     WHERE ro.invoice_status = 'Approved'
       AND {$scopeOrderSql}
     ORDER BY ro.created_at DESC, ro.id DESC
     LIMIT {$limit}";

$latestOrders = ozie_distributor_dashboard_all(
    $db,
    $latestSql,
    array_merge([$userId, $distributorId], $scopeOrderParams)
);

$pendingSql = "SELECT
        i.id AS invoice_id,
        i.invoice_number,
        i.order_id,
        i.invoice_date,
        i.due_date,
        i.payment_status,
        i.payment_method,
        i.subtotal AS invoice_total,
        i.paid_amount,
        i.due_amount,
        {$outstandingExpr} AS outstanding_amount,
        i.created_at,
        COALESCE(
            (SELECT r1.shop_name FROM retailer r1 WHERE r1.user_id = i.retailer_id LIMIT 1),
            (SELECT r2.shop_name FROM retailer r2 WHERE r2.id = i.retailer_id LIMIT 1),
            (SELECT r3.name FROM retailer r3 WHERE r3.user_id = i.retailer_id LIMIT 1),
            (SELECT r4.name FROM retailer r4 WHERE r4.id = i.retailer_id LIMIT 1),
            CONCAT('Retailer #', i.retailer_id)
        ) AS retailer_name,
        COALESCE(
            (SELECT r1.city FROM retailer r1 WHERE r1.user_id = i.retailer_id LIMIT 1),
            (SELECT r2.city FROM retailer r2 WHERE r2.id = i.retailer_id LIMIT 1)
        ) AS city,
        COALESCE(
            (SELECT r1.mobile FROM retailer r1 WHERE r1.user_id = i.retailer_id LIMIT 1),
            (SELECT r2.mobile FROM retailer r2 WHERE r2.id = i.retailer_id LIMIT 1)
        ) AS retailer_mobile
     FROM invoices i
     WHERE LOWER(COALESCE(i.payment_status, '')) IN ('pending', 'due')
       AND {$scopeInvoiceSql}
     ORDER BY COALESCE(i.due_date, DATE(i.created_at)) ASC, i.id DESC
     LIMIT {$limit}";

$pendingPayments = ozie_distributor_dashboard_all($db, $pendingSql, $scopeInvoiceParams);

$quickActions = [
    ['key' => 'catalog', 'title' => 'Catalog', 'subtitle' => 'Browse Products', 'icon' => 'ti-packages', 'screen' => 'catalog', 'web_path' => 'admin-product.php', 'sort_order' => 1],
    ['key' => 'orders', 'title' => 'Orders', 'subtitle' => 'Approved Orders', 'icon' => 'ti-receipt', 'screen' => 'orders', 'web_path' => 'approved-orders-list.php', 'sort_order' => 2],
    ['key' => 'payments', 'title' => 'Payments', 'subtitle' => 'Manage Payments', 'icon' => 'ti-cash', 'screen' => 'payments', 'web_path' => 'distributor_manage_payments.php', 'sort_order' => 3],
    ['key' => 'place_order', 'title' => 'Place Order', 'subtitle' => 'Order Stock', 'icon' => 'ti-shopping-cart', 'screen' => 'place_order', 'web_path' => 'distributor-order-products.php', 'sort_order' => 4],
    ['key' => 'whatsapp', 'title' => 'Broadcast', 'subtitle' => 'Customer Chats', 'icon' => 'ti-brand-whatsapp', 'screen' => 'whatsapp', 'web_path' => 'whatsapp-chat.php', 'sort_order' => 5],
    ['key' => 'live_track', 'title' => 'Live Track', 'subtitle' => 'Track Deliveries', 'icon' => 'ti-map-pin', 'screen' => 'live_track', 'web_path' => 'view-reports.php', 'sort_order' => 6],
];

$firstName = preg_split('/\s+/', $distributorName)[0] ?? 'Distributor';
$firstName = $firstName !== '' ? $firstName : 'Distributor';

$latestApproved = array_map(static function (array $row): array {
    return [
        'order_id' => (int)$row['order_id'],
        'order_number' => (string)$row['order_number'],
        'invoice_number' => $row['invoice_number'] !== null ? (string)$row['invoice_number'] : null,
        'po_number' => $row['po_number'] !== null ? (string)$row['po_number'] : null,
        'retailer_name' => (string)$row['retailer_name'],
        'retailer_mobile' => $row['retailer_mobile'] ?: null,
        'city' => $row['city'] ?: null,
        'total' => (float)$row['total'],
        'invoice_status' => (string)$row['invoice_status'],
        'payment_status' => $row['payment_status'] ?: null,
        'payment_method' => $row['payment_method'] ?: null,
        'created_at' => $row['created_at'] ?: null,
        'invoice_date' => $row['invoice_date'] ?: null,
        'detail_web_path' => 'distributor_view_order.php?order_id=' . (int)$row['order_id'],
    ];
}, $latestOrders);

$pendingList = array_map(static function (array $row): array {
    $dueDate = !empty($row['due_date']) && $row['due_date'] !== '0000-00-00' ? $row['due_date'] : null;
    $isOverdue = $dueDate !== null && strtotime($dueDate) < strtotime(date('Y-m-d'));
    return [
        'invoice_id' => (int)$row['invoice_id'],
        'invoice_number' => $row['invoice_number'] ?: ('INV-' . (int)$row['invoice_id']),
        'order_id' => $row['order_id'] !== null ? (int)$row['order_id'] : null,
        'retailer_name' => (string)$row['retailer_name'],
        'retailer_mobile' => $row['retailer_mobile'] ?: null,
        'city' => $row['city'] ?: null,
        'invoice_total' => (float)$row['invoice_total'],
        'paid_amount' => (float)$row['paid_amount'],
        'due_amount' => (float)$row['outstanding_amount'],
        'payment_status' => (string)$row['payment_status'],
        'payment_method' => $row['payment_method'] ?: null,
        'due_date' => $dueDate,
        'is_overdue' => $isOverdue,
        'status_label' => $isOverdue ? 'Overdue' : 'Pending',
        'created_at' => $row['created_at'] ?: null,
    ];
}, $pendingPayments);

ok([
    'distributor' => [
        'id' => $distributorId,
        'user_id' => $userId,
        'name' => $distributorName,
        'first_name' => $firstName,
        'city' => $dist['city'] ?: null,
        'state' => $dist['state'] ?: null,
    ],
    'summary' => [
        'today_orders' => (int)($todayStats['today_orders'] ?? 0),
        'today_order_value' => (float)($todayStats['today_order_value'] ?? 0),
        'pending_drafts' => (int)($todayStats['pending_drafts'] ?? 0),
        'dispatch_count' => (int)($todayStats['dispatch_count'] ?? 0),
        'pending_payments_count' => (int)($pendingSummary['pending_count'] ?? 0),
        'pending_payments_amount' => (float)($pendingSummary['pending_amount'] ?? 0),
    ],
    'quick_actions' => $quickActions,
    'latest_approved_orders' => $latestApproved,
    'pending_payments' => $pendingList,
    'meta' => [
        'timezone' => 'Asia/Kolkata',
        'list_limit' => $limit,
        'generated_at' => date('c'),
    ],
], 'Distributor dashboard loaded successfully.');
