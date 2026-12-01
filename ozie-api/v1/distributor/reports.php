<?php
/**
 * Ozie API — Distributor Reports
 * GET /ozie-api/index.php?route=v1/distributor/reports&period=3&limit=10
 * Auth: Bearer token for an active distributor account.
 *
 * All records are scoped to the authenticated distributor through purchase_orders,
 * retailer.distributor_id, and/or retailer_distributor_mapping. The handler fails
 * closed if it cannot establish a distributor-to-retailer relationship.
 */

if (!defined('OZIE_API')) {
    http_response_code(403);
    header('Content-Type: application/json; charset=utf-8');
    header('X-Content-Type-Options: nosniff');
    echo '{"success":false,"message":"Direct access is not permitted.","data":null,"errors":null}';
    exit;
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
if (!$db instanceof mysqli) {
    fail('Database connection is unavailable.', 503);
}

$GLOBALS['__ozie_distributor_report_warnings'] = [];
$GLOBALS['__ozie_distributor_report_schema'] = [];

function ozie_dist_report_warn(string $message): void
{
    $GLOBALS['__ozie_distributor_report_warnings'][] = $message;
}

function ozie_dist_report_table_exists(mysqli $db, string $table): bool
{
    if (!preg_match('/^[a-zA-Z0-9_]+$/', $table)) return false;
    static $cache = [];
    if (array_key_exists($table, $cache)) return $cache[$table];
    $stmt = $db->prepare("SELECT 1 FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name = ? LIMIT 1");
    if (!$stmt) return $cache[$table] = false;
    $stmt->bind_param('s', $table);
    $stmt->execute();
    $result = $stmt->get_result();
    $cache[$table] = ($result instanceof mysqli_result && $result->num_rows > 0);
    if ($result instanceof mysqli_result) $result->free();
    $stmt->close();
    return $cache[$table];
}

function ozie_dist_report_columns(mysqli $db, string $table): array
{
    if (!preg_match('/^[a-zA-Z0-9_]+$/', $table)) return [];
    if (array_key_exists($table, $GLOBALS['__ozie_distributor_report_schema'])) {
        return $GLOBALS['__ozie_distributor_report_schema'][$table];
    }
    $columns = [];
    if (ozie_dist_report_table_exists($db, $table)) {
        $result = $db->query("SHOW COLUMNS FROM `{$table}`");
        if ($result instanceof mysqli_result) {
            while ($row = $result->fetch_assoc()) {
                if (!empty($row['Field'])) $columns[] = (string)$row['Field'];
            }
            $result->free();
        }
    }
    $GLOBALS['__ozie_distributor_report_schema'][$table] = $columns;
    return $columns;
}

function ozie_dist_report_has(array $columns, string $column): bool
{
    return in_array($column, $columns, true);
}

function ozie_dist_report_query(mysqli $db, string $sql, array $params = []): array
{
    try {
        $stmt = $db->prepare($sql);
        if (!$stmt) throw new RuntimeException($db->error ?: 'Prepare failed');
        if ($params) {
            $types = '';
            foreach ($params as $value) {
                $types .= is_int($value) ? 'i' : (is_float($value) ? 'd' : 's');
            }
            $bind = [$types];
            foreach ($params as $key => &$value) $bind[] = &$value;
            unset($value);
            if (!call_user_func_array([$stmt, 'bind_param'], $bind)) {
                throw new RuntimeException('Parameter binding failed');
            }
        }
        if (!$stmt->execute()) throw new RuntimeException($stmt->error ?: 'Execute failed');
        $result = $stmt->get_result();
        $rows = $result instanceof mysqli_result ? ($result->fetch_all(MYSQLI_ASSOC) ?: []) : [];
        if ($result instanceof mysqli_result) $result->free();
        $stmt->close();
        return $rows;
    } catch (Throwable $e) {
        error_log('[ozie-distributor-reports] ' . $e->getMessage());
        ozie_dist_report_warn('Some report data could not be loaded.');
        return [];
    }
}

function ozie_dist_report_one(mysqli $db, string $sql, array $params = []): array
{
    $rows = ozie_dist_report_query($db, $sql, $params);
    return $rows[0] ?? [];
}

function ozie_dist_report_pair_params(int $userId, int $distributorId): array
{
    return [$userId, $distributorId];
}

/** SQL predicate resolving the retailer's distributor assignment for a retailer key. */
function ozie_dist_report_retailer_scope(mysqli $db, string $retailerKeySql, int $userId, int $distributorId): array
{
    $parts = [];
    $params = [];
    $retailerCols = ozie_dist_report_columns($db, 'retailer');

    if (ozie_dist_report_has($retailerCols, 'distributor_id')) {
        $retailerMatch = [];
        if (ozie_dist_report_has($retailerCols, 'user_id')) $retailerMatch[] = "r_scope.user_id = {$retailerKeySql}";
        if (ozie_dist_report_has($retailerCols, 'id')) $retailerMatch[] = "r_scope.id = {$retailerKeySql}";
        if ($retailerMatch) {
            $parts[] = '(EXISTS (SELECT 1 FROM retailer r_scope WHERE (' . implode(' OR ', $retailerMatch) . ') AND r_scope.distributor_id IN (?, ?)))';
            $params = array_merge($params, ozie_dist_report_pair_params($userId, $distributorId));
        }
    }

    if (ozie_dist_report_table_exists($db, 'retailer_distributor_mapping')) {
        $mapCols = ozie_dist_report_columns($db, 'retailer_distributor_mapping');
        if (ozie_dist_report_has($mapCols, 'retailer_id') && ozie_dist_report_has($mapCols, 'distributor_id')) {
            $mapPredicates = ["rdm_scope.retailer_id = {$retailerKeySql}"];
            if (ozie_dist_report_has($retailerCols, 'id') && ozie_dist_report_has($retailerCols, 'user_id')) {
                $mapPredicates[] = "rdm_scope.retailer_id = (SELECT r_map.id FROM retailer r_map WHERE r_map.user_id = {$retailerKeySql} LIMIT 1)";
            }
            $mapSql = 'EXISTS (SELECT 1 FROM retailer_distributor_mapping rdm_scope WHERE (' . implode(' OR ', $mapPredicates) . ') AND rdm_scope.distributor_id IN (?, ?)';
            if (ozie_dist_report_has($mapCols, 'status')) $mapSql .= " AND LOWER(COALESCE(rdm_scope.status, 'active')) = 'active'";
            $mapSql .= ')';
            $parts[] = $mapSql;
            $params = array_merge($params, ozie_dist_report_pair_params($userId, $distributorId));
        }
    }
    return [$parts ? '(' . implode(' OR ', $parts) . ')' : '0=1', $params, count($parts) > 0];
}

/** SQL predicate limiting retailer_orders rows to this distributor. */
function ozie_dist_report_order_scope(mysqli $db, string $orderAlias, int $userId, int $distributorId): array
{
    $parts = [];
    $params = [];
    $orderCols = ozie_dist_report_columns($db, 'retailer_orders');

    if (ozie_dist_report_table_exists($db, 'purchase_orders')) {
        $poCols = ozie_dist_report_columns($db, 'purchase_orders');
        if (ozie_dist_report_has($poCols, 'order_id') && ozie_dist_report_has($poCols, 'distributor_id') && ozie_dist_report_has($orderCols, 'id')) {
            $parts[] = "EXISTS (SELECT 1 FROM purchase_orders po_scope WHERE po_scope.order_id = {$orderAlias}.id AND po_scope.distributor_id IN (?, ?))";
            $params = array_merge($params, ozie_dist_report_pair_params($userId, $distributorId));
        }
    }

    if (ozie_dist_report_has($orderCols, 'user_id')) {
        [$retailerScope, $retailerParams, $hasRetailerScope] = ozie_dist_report_retailer_scope($db, "{$orderAlias}.user_id", $userId, $distributorId);
        if ($hasRetailerScope) {
            $parts[] = $retailerScope;
            $params = array_merge($params, $retailerParams);
        }
    }

    return [$parts ? '(' . implode(' OR ', $parts) . ')' : '0=1', $params, count($parts) > 0];
}

/** SQL predicate limiting invoices to this distributor. */
function ozie_dist_report_invoice_scope(mysqli $db, string $invoiceAlias, int $userId, int $distributorId): array
{
    $parts = [];
    $params = [];
    $invoiceCols = ozie_dist_report_columns($db, 'invoices');

    if (ozie_dist_report_table_exists($db, 'purchase_orders') && ozie_dist_report_has($invoiceCols, 'order_id')) {
        $poCols = ozie_dist_report_columns($db, 'purchase_orders');
        if (ozie_dist_report_has($poCols, 'order_id') && ozie_dist_report_has($poCols, 'distributor_id')) {
            $parts[] = "EXISTS (SELECT 1 FROM purchase_orders po_invoice_scope WHERE po_invoice_scope.order_id = {$invoiceAlias}.order_id AND po_invoice_scope.distributor_id IN (?, ?))";
            $params = array_merge($params, ozie_dist_report_pair_params($userId, $distributorId));
        }
    }

    $invoiceRetailerKeyParts = [];
    if (ozie_dist_report_has($invoiceCols, 'retailer_id')) $invoiceRetailerKeyParts[] = "{$invoiceAlias}.retailer_id";
    if (ozie_dist_report_has($invoiceCols, 'user_id')) $invoiceRetailerKeyParts[] = "{$invoiceAlias}.user_id";
    if ($invoiceRetailerKeyParts) {
        $keySql = count($invoiceRetailerKeyParts) === 1 ? $invoiceRetailerKeyParts[0] : 'COALESCE(' . implode(', ', $invoiceRetailerKeyParts) . ')';
        [$retailerScope, $retailerParams, $hasRetailerScope] = ozie_dist_report_retailer_scope($db, $keySql, $userId, $distributorId);
        if ($hasRetailerScope) {
            $parts[] = $retailerScope;
            $params = array_merge($params, $retailerParams);
        }
    }

    if (ozie_dist_report_has($invoiceCols, 'order_id') && ozie_dist_report_has(ozie_dist_report_columns($db, 'retailer_orders'), 'id')) {
        [$orderScope, $orderParams, $hasOrderScope] = ozie_dist_report_order_scope($db, 'ro_invoice_scope', $userId, $distributorId);
        if ($hasOrderScope) {
            $parts[] = "EXISTS (SELECT 1 FROM retailer_orders ro_invoice_scope WHERE ro_invoice_scope.id = {$invoiceAlias}.order_id AND {$orderScope})";
            $params = array_merge($params, $orderParams);
        }
    }

    return [$parts ? '(' . implode(' OR ', $parts) . ')' : '0=1', $params, count($parts) > 0];
}

function ozie_dist_report_retailer_name_sql(mysqli $db, string $retailerKeySql): string
{
    $parts = [];
    $rCols = ozie_dist_report_columns($db, 'retailer');
    if (ozie_dist_report_has($rCols, 'shop_name')) $parts[] = "(SELECT NULLIF(rn.shop_name,'') FROM retailer rn WHERE " . (ozie_dist_report_has($rCols, 'user_id') ? "rn.user_id = {$retailerKeySql}" : '1=0') . ' LIMIT 1)';
    if (ozie_dist_report_has($rCols, 'name')) $parts[] = "(SELECT NULLIF(rn2.name,'') FROM retailer rn2 WHERE " . (ozie_dist_report_has($rCols, 'user_id') ? "rn2.user_id = {$retailerKeySql}" : '1=0') . ' LIMIT 1)';
    if (ozie_dist_report_has($rCols, 'name') && ozie_dist_report_has($rCols, 'id')) $parts[] = "(SELECT NULLIF(rn3.name,'') FROM retailer rn3 WHERE rn3.id = {$retailerKeySql} LIMIT 1)";
    if (ozie_dist_report_table_exists($db, 'users') && ozie_dist_report_has(ozie_dist_report_columns($db, 'users'), 'name')) $parts[] = "(SELECT NULLIF(un.name,'') FROM users un WHERE un.id = {$retailerKeySql} LIMIT 1)";
    $parts[] = "CONCAT('Retailer #', {$retailerKeySql})";
    return 'COALESCE(' . implode(', ', $parts) . ')';
}

function ozie_dist_report_retailer_city_sql(mysqli $db, string $retailerKeySql): string
{
    $rCols = ozie_dist_report_columns($db, 'retailer');
    if (ozie_dist_report_has($rCols, 'city') && ozie_dist_report_has($rCols, 'user_id')) {
        return "(SELECT NULLIF(rc.city,'') FROM retailer rc WHERE rc.user_id = {$retailerKeySql} LIMIT 1)";
    }
    return 'NULL';
}

function ozie_dist_report_period_sql(string $alias, string $column, int $period): string
{
    if ($period === 100) return '';
    return " AND {$alias}.`{$column}` >= DATE_SUB(CURDATE(), INTERVAL {$period} MONTH)";
}

// Resolve distributor profile for the authenticated login.
$distCols = ozie_dist_report_columns($db, 'distributor');
if (!$distCols || !ozie_dist_report_has($distCols, 'user_id') || !ozie_dist_report_has($distCols, 'id')) {
    fail('Distributor profile table is unavailable.', 503);
}
$distSelect = ['id', 'user_id'];
foreach (['name', 'status', 'city', 'state'] as $optional) {
    if (ozie_dist_report_has($distCols, $optional)) $distSelect[] = $optional;
}
$dist = ozie_dist_report_one($db,
    'SELECT ' . implode(', ', array_map(static function ($c) { return '`' . $c . '`'; }, $distSelect)) . ' FROM distributor WHERE user_id = ? LIMIT 1',
    [$userId]
);
if (!$dist) fail('Distributor profile was not found for this account.', 404);
if (strtolower((string)($dist['status'] ?? 'active')) === 'inactive') fail('This distributor account is inactive.', 403);

$distributorId = (int)$dist['id'];
$distributorName = trim((string)($dist['name'] ?? '')) ?: (string)($user['name'] ?? 'Distributor');

// Period: same convention as distributor-report.php (0 = all time, default 3 months).
$periodInput = isset($_GET['period']) ? (int)$_GET['period'] : 3;
$allowedPeriods = [0, 1, 3, 6, 12, 24];
if (!in_array($periodInput, $allowedPeriods, true)) {
    fail('Invalid period. Allowed values: 0, 1, 3, 6, 12, 24.', 422);
}
$period = $periodInput === 0 ? 100 : $periodInput;
$periodLabel = $period === 100 ? 'All Time' : 'Last ' . $period . ' Months';
$limit = isset($_GET['limit']) ? (int)$_GET['limit'] : 10;
$limit = max(1, min(50, $limit));

$orderCols = ozie_dist_report_columns($db, 'retailer_orders');
if (!$orderCols || !ozie_dist_report_has($orderCols, 'id') || !ozie_dist_report_has($orderCols, 'user_id') || !ozie_dist_report_has($orderCols, 'total')) {
    fail('Order report schema is incomplete.', 503);
}
[$orderScopeSql, $orderScopeParams, $hasOrderScope] = ozie_dist_report_order_scope($db, 'ro', $userId, $distributorId);
if (!$hasOrderScope) {
    error_log('[ozie-distributor-reports] No distributor-to-retailer/order scope could be established.');
    fail('Distributor retailer assignment could not be resolved. Please contact support.', 503);
}
$orderDateColumn = ozie_dist_report_has($orderCols, 'created_at') ? 'created_at' : (ozie_dist_report_has($orderCols, 'invoice_date') ? 'invoice_date' : 'id');
$orderDateSql = $orderDateColumn === 'id' ? '' : ozie_dist_report_period_sql('ro', $orderDateColumn, $period);
if ($orderDateColumn === 'id' && $period !== 100) ozie_dist_report_warn('Order date column is unavailable; period filtering could not be applied to order reports.');
$orderStatusSql = '';
if (ozie_dist_report_has($orderCols, 'invoice_status')) {
    $orderStatusSql = " AND LOWER(COALESCE(ro.invoice_status,'')) NOT IN ('cancelled', 'canceled', 'deleted', 'draft')";
}
$retailerNameSql = ozie_dist_report_retailer_name_sql($db, 'ro.user_id');
$retailerCitySql = ozie_dist_report_retailer_city_sql($db, 'ro.user_id');

// Core sales summary.
$summary = ozie_dist_report_one($db,
    "SELECT COUNT(DISTINCT ro.id) AS total_orders,
            COALESCE(SUM(ro.total),0) AS total_sales,
            COALESCE(AVG(ro.total),0) AS average_order_value,
            COUNT(DISTINCT ro.user_id) AS retailers_served
     FROM retailer_orders ro
     WHERE {$orderScopeSql}{$orderDateSql}{$orderStatusSql}",
    $orderScopeParams
);

// Top retailers by sales.
$topRetailersSales = ozie_dist_report_query($db,
    "SELECT ro.user_id AS retailer_user_id,
            MAX({$retailerNameSql}) AS retailer_name,
            MAX({$retailerCitySql}) AS city,
            COALESCE(SUM(ro.total),0) AS total_sales,
            COUNT(DISTINCT ro.id) AS order_count,
            COALESCE(AVG(ro.total),0) AS average_order_value
     FROM retailer_orders ro
     WHERE {$orderScopeSql}{$orderDateSql}{$orderStatusSql}
     GROUP BY ro.user_id
     HAVING total_sales > 0
     ORDER BY total_sales DESC
     LIMIT {$limit}",
    $orderScopeParams
);

// Invoice scope is separate because some invoices store retailer_id, others user_id,
// and legacy invoices can only be reached through retailer_orders.order_id.
$invoiceCols = ozie_dist_report_columns($db, 'invoices');
[$invoiceScopeSql, $invoiceScopeParams, $hasInvoiceScope] = ozie_dist_report_invoice_scope($db, 'i', $userId, $distributorId);
$topRetailersOutstanding = [];
$monthlyOutstanding = [];
$pendingSummary = ['pending_invoices' => 0, 'outstanding_amount' => 0];
$outstandingExpr = null;
$invoiceTotalExpr = null;
if ($invoiceCols && $hasInvoiceScope && ozie_dist_report_has($invoiceCols, 'payment_status')) {
    $invoiceTotalColumn = ozie_dist_report_has($invoiceCols, 'subtotal') ? 'subtotal' : (ozie_dist_report_has($invoiceCols, 'total') ? 'total' : null);
    if ($invoiceTotalColumn !== null) {
        $invoiceTotalExpr = "COALESCE(i.`{$invoiceTotalColumn}`,0)";
        $paidExpr = ozie_dist_report_has($invoiceCols, 'paid_amount') ? 'COALESCE(i.paid_amount,0)' : '0';
        $dueExpr = ozie_dist_report_has($invoiceCols, 'due_amount') ? 'COALESCE(i.due_amount,0)' : '0';
        $outstandingExpr = "CASE WHEN {$dueExpr} > 0 THEN {$dueExpr} WHEN {$paidExpr} > 0 THEN GREATEST({$invoiceTotalExpr} - {$paidExpr},0) ELSE {$invoiceTotalExpr} END";

        $invoiceRetailerKeyParts = [];
        if (ozie_dist_report_has($invoiceCols, 'retailer_id')) {
            $rCols = ozie_dist_report_columns($db, 'retailer');
            if (ozie_dist_report_has($rCols, 'id') && ozie_dist_report_has($rCols, 'user_id')) {
                $invoiceRetailerKeyParts[] = "COALESCE((SELECT rk.user_id FROM retailer rk WHERE rk.id = i.retailer_id LIMIT 1), NULLIF(i.retailer_id,0))";
            } else {
                $invoiceRetailerKeyParts[] = 'i.retailer_id';
            }
        }
        if (ozie_dist_report_has($invoiceCols, 'user_id')) $invoiceRetailerKeyParts[] = 'NULLIF(i.user_id,0)';
        if (ozie_dist_report_has($invoiceCols, 'order_id')) $invoiceRetailerKeyParts[] = '(SELECT rko.user_id FROM retailer_orders rko WHERE rko.id = i.order_id LIMIT 1)';
        $invoiceRetailerKeySql = count($invoiceRetailerKeyParts) > 1 ? 'COALESCE(' . implode(', ', $invoiceRetailerKeyParts) . ')' : ($invoiceRetailerKeyParts[0] ?? '0');
        $invoiceRetailerNameSql = ozie_dist_report_retailer_name_sql($db, $invoiceRetailerKeySql);
        $invoiceRetailerCitySql = ozie_dist_report_retailer_city_sql($db, $invoiceRetailerKeySql);
        $paymentDateColumn = ozie_dist_report_has($invoiceCols, 'invoice_date') ? 'invoice_date' : (ozie_dist_report_has($invoiceCols, 'created_at') ? 'created_at' : null);
        $invoicePeriodSql = $paymentDateColumn ? ozie_dist_report_period_sql('i', $paymentDateColumn, $period) : '';
        $pendingWhere = "LOWER(COALESCE(i.payment_status,'')) IN ('pending','due','unpaid','overdue','partial','partially paid')";

        $pendingSummary = ozie_dist_report_one($db,
            "SELECT COUNT(*) AS pending_invoices, COALESCE(SUM({$outstandingExpr}),0) AS outstanding_amount
             FROM invoices i WHERE {$pendingWhere} AND {$invoiceScopeSql}{$invoicePeriodSql}",
            $invoiceScopeParams
        ) ?: $pendingSummary;

        $topRetailersOutstanding = ozie_dist_report_query($db,
            "SELECT {$invoiceRetailerKeySql} AS retailer_user_id,
                    MAX({$invoiceRetailerNameSql}) AS retailer_name,
                    MAX({$invoiceRetailerCitySql}) AS city,
                    COALESCE(SUM({$outstandingExpr}),0) AS outstanding_amount,
                    COUNT(DISTINCT i.id) AS unpaid_invoices
             FROM invoices i
             WHERE {$pendingWhere} AND {$invoiceScopeSql}{$invoicePeriodSql}
             GROUP BY retailer_user_id
             HAVING outstanding_amount > 0
             ORDER BY outstanding_amount DESC
             LIMIT {$limit}",
            $invoiceScopeParams
        );

        $monthlyInvoiceDate = $paymentDateColumn ?: (ozie_dist_report_has($invoiceCols, 'id') ? 'id' : null);
        if ($monthlyInvoiceDate && $monthlyInvoiceDate !== 'id') {
            $monthlyOutstanding = ozie_dist_report_query($db,
                "SELECT DATE_FORMAT(i.`{$monthlyInvoiceDate}`, '%Y-%m') AS month_key,
                        COALESCE(SUM({$outstandingExpr}),0) AS outstanding_amount,
                        COUNT(DISTINCT i.id) AS invoice_count
                 FROM invoices i
                 WHERE {$pendingWhere} AND {$invoiceScopeSql}{$invoicePeriodSql}
                 GROUP BY DATE_FORMAT(i.`{$monthlyInvoiceDate}`, '%Y-%m')
                 ORDER BY month_key ASC",
                $invoiceScopeParams
            );
        }
    } else {
        ozie_dist_report_warn('Invoice total column is unavailable; outstanding reports are empty.');
    }
} else {
    ozie_dist_report_warn('Invoice payment data is unavailable for this database schema.');
}


// If invoice records are not available for a legacy installation, fall back to the
// distributor-scoped retailer order payment status and order total.
if (!$topRetailersOutstanding && ozie_dist_report_has($orderCols, 'payment_status')) {
    $paidOrderExpr = ozie_dist_report_has($orderCols, 'paid_amount') ? 'COALESCE(ro.paid_amount,0)' : '0';
    $dueOrderExpr = ozie_dist_report_has($orderCols, 'due_amount') ? 'COALESCE(ro.due_amount,0)' : '0';
    $orderOutstandingExpr = "CASE WHEN {$dueOrderExpr} > 0 THEN {$dueOrderExpr} WHEN {$paidOrderExpr} > 0 THEN GREATEST(COALESCE(ro.total,0)-{$paidOrderExpr},0) ELSE COALESCE(ro.total,0) END";
    $topRetailersOutstanding = ozie_dist_report_query($db,
        "SELECT ro.user_id AS retailer_user_id,
                MAX({$retailerNameSql}) AS retailer_name,
                MAX({$retailerCitySql}) AS city,
                COALESCE(SUM({$orderOutstandingExpr}),0) AS outstanding_amount,
                COUNT(DISTINCT ro.id) AS unpaid_invoices
         FROM retailer_orders ro
         WHERE LOWER(COALESCE(ro.payment_status,'')) IN ('pending','due','unpaid','overdue','partial','partially paid')
           AND {$orderScopeSql}{$orderDateSql}{$orderStatusSql}
         GROUP BY ro.user_id
         HAVING outstanding_amount > 0
         ORDER BY outstanding_amount DESC
         LIMIT {$limit}",
        $orderScopeParams
    );
    if (!$invoiceCols) {
        $fallbackPending = ozie_dist_report_one($db,
            "SELECT COUNT(DISTINCT ro.id) AS pending_invoices, COALESCE(SUM({$orderOutstandingExpr}),0) AS outstanding_amount
             FROM retailer_orders ro
             WHERE LOWER(COALESCE(ro.payment_status,'')) IN ('pending','due','unpaid','overdue','partial','partially paid')
               AND {$orderScopeSql}{$orderDateSql}{$orderStatusSql}",
            $orderScopeParams
        );
        if ($fallbackPending) $pendingSummary = $fallbackPending;
    }
}


// Keep legacy order-only payment rows visible when invoice rows have not yet been backfilled.
if ((int)($pendingSummary['pending_invoices'] ?? 0) === 0 && ozie_dist_report_has($orderCols, 'payment_status')) {
    $paidOrderFallback = ozie_dist_report_has($orderCols, 'paid_amount') ? 'COALESCE(ro.paid_amount,0)' : '0';
    $dueOrderFallback = ozie_dist_report_has($orderCols, 'due_amount') ? 'COALESCE(ro.due_amount,0)' : '0';
    $orderOutstandingFallback = "CASE WHEN {$dueOrderFallback} > 0 THEN {$dueOrderFallback} WHEN {$paidOrderFallback} > 0 THEN GREATEST(COALESCE(ro.total,0)-{$paidOrderFallback},0) ELSE COALESCE(ro.total,0) END";
    $pendingSummaryFallback = ozie_dist_report_one($db,
        "SELECT COUNT(DISTINCT ro.id) AS pending_invoices, COALESCE(SUM({$orderOutstandingFallback}),0) AS outstanding_amount
         FROM retailer_orders ro
         WHERE LOWER(COALESCE(ro.payment_status,'')) IN ('pending','due','unpaid','overdue','partial','partially paid')
           AND {$orderScopeSql}{$orderDateSql}{$orderStatusSql}",
        $orderScopeParams
    );
    if ($pendingSummaryFallback) $pendingSummary = $pendingSummaryFallback;
}
if (!$monthlyOutstanding && ozie_dist_report_has($orderCols, 'payment_status') && $orderDateColumn !== 'id') {
    $paidOrderFallback = ozie_dist_report_has($orderCols, 'paid_amount') ? 'COALESCE(ro.paid_amount,0)' : '0';
    $dueOrderFallback = ozie_dist_report_has($orderCols, 'due_amount') ? 'COALESCE(ro.due_amount,0)' : '0';
    $orderOutstandingFallback = "CASE WHEN {$dueOrderFallback} > 0 THEN {$dueOrderFallback} WHEN {$paidOrderFallback} > 0 THEN GREATEST(COALESCE(ro.total,0)-{$paidOrderFallback},0) ELSE COALESCE(ro.total,0) END";
    $monthlyOutstanding = ozie_dist_report_query($db,
        "SELECT DATE_FORMAT(ro.`{$orderDateColumn}`, '%Y-%m') AS month_key,
                COALESCE(SUM({$orderOutstandingFallback}),0) AS outstanding_amount,
                COUNT(DISTINCT ro.id) AS invoice_count
         FROM retailer_orders ro
         WHERE LOWER(COALESCE(ro.payment_status,'')) IN ('pending','due','unpaid','overdue','partial','partially paid')
           AND {$orderScopeSql}{$orderDateSql}{$orderStatusSql}
         GROUP BY month_key ORDER BY month_key ASC",
        $orderScopeParams
    );
}

// Fastest-selling products using the website's canonical retailer_order_details schema.
$fastestProducts = [];
$detailTable = null;
$detailCols = [];
$qtyColumn = null;
$priceColumn = null;
$lineTotalColumn = null;
foreach (['retailer_order_details', 'retailer_order_items'] as $candidateTable) {
    $candidateCols = ozie_dist_report_columns($db, $candidateTable);
    if ($candidateCols && ozie_dist_report_has($candidateCols, 'order_id') && ozie_dist_report_has($candidateCols, 'product_id')) {
        $detailTable = $candidateTable;
        $detailCols = $candidateCols;
        break;
    }
}
$productCols = ozie_dist_report_columns($db, 'products');
$topProductIds = [];
if ($detailTable && ozie_dist_report_has($productCols, 'id') && ozie_dist_report_has($productCols, 'name')) {
    $qtyColumn = null;
    foreach (['product_quantity', 'quantity', 'qty'] as $candidate) if (ozie_dist_report_has($detailCols, $candidate)) { $qtyColumn = $candidate; break; }
    $priceColumn = null;
    foreach (['product_price', 'unit_price', 'price'] as $candidate) if (ozie_dist_report_has($detailCols, $candidate)) { $priceColumn = $candidate; break; }
    $lineTotalColumn = null;
    foreach (['product_totalprice', 'line_total', 'total_price', 'subtotal'] as $candidate) if (ozie_dist_report_has($detailCols, $candidate)) { $lineTotalColumn = $candidate; break; }
    if ($qtyColumn) {
        $qtyExpr = "COALESCE(od.`{$qtyColumn}`,0)";
        $priceExpr = $priceColumn ? "COALESCE(od.`{$priceColumn}`,0)" : '0';
        $revenueExpr = $lineTotalColumn
            ? "SUM(CASE WHEN od.`{$lineTotalColumn}` IS NOT NULL THEN od.`{$lineTotalColumn}` ELSE ({$qtyExpr} * {$priceExpr}) END)"
            : "SUM({$qtyExpr} * {$priceExpr})";
        $detailDateSql = $orderDateSql;
        $fastestProducts = ozie_dist_report_query($db,
            "SELECT p.id AS product_id, p.name AS product_name,
                    " . (ozie_dist_report_has($productCols, 'category_id') ? 'p.category_id' : 'NULL') . " AS category_id,
                    SUM({$qtyExpr}) AS total_quantity,
                    {$revenueExpr} AS total_revenue,
                    COUNT(DISTINCT ro.id) AS order_count
             FROM `{$detailTable}` od
             INNER JOIN retailer_orders ro ON ro.id = od.order_id
             INNER JOIN products p ON p.id = od.product_id
             WHERE {$orderScopeSql}{$detailDateSql}{$orderStatusSql}
             GROUP BY p.id, p.name" . (ozie_dist_report_has($productCols, 'category_id') ? ', p.category_id' : '') . "
             HAVING total_quantity > 0
             ORDER BY total_quantity DESC, total_revenue DESC
             LIMIT {$limit}",
            $orderScopeParams
        );
        $topProductIds = array_values(array_filter(array_map(static function ($row) { return (int)($row['product_id'] ?? 0); }, $fastestProducts)));
    }
}


// Legacy compatibility: some older approved orders store line items only in invoice_items.
if (!$fastestProducts && $invoiceCols && $hasInvoiceScope && ozie_dist_report_table_exists($db, 'invoice_items')) {
    $iiCols = ozie_dist_report_columns($db, 'invoice_items');
    if (ozie_dist_report_has($iiCols, 'invoice_id') && ozie_dist_report_has($iiCols, 'product_id') &&
        ozie_dist_report_has($productCols, 'id') && ozie_dist_report_has($productCols, 'name')) {
        $iiQtyColumn = null;
        foreach (['quantity', 'product_quantity', 'qty'] as $candidate) if (ozie_dist_report_has($iiCols, $candidate)) { $iiQtyColumn = $candidate; break; }
        $iiPriceColumn = null;
        foreach (['price', 'product_price', 'unit_price'] as $candidate) if (ozie_dist_report_has($iiCols, $candidate)) { $iiPriceColumn = $candidate; break; }
        $iiTotalColumn = null;
        foreach (['total_price', 'line_total', 'product_totalprice', 'subtotal'] as $candidate) if (ozie_dist_report_has($iiCols, $candidate)) { $iiTotalColumn = $candidate; break; }
        if ($iiQtyColumn) {
            $iiQtyExpr = "COALESCE(ii.`{$iiQtyColumn}`,0)";
            $iiPriceExpr = $iiPriceColumn ? "COALESCE(ii.`{$iiPriceColumn}`,0)" : '0';
            $iiRevenueExpr = $iiTotalColumn
                ? "SUM(CASE WHEN ii.`{$iiTotalColumn}` IS NOT NULL THEN ii.`{$iiTotalColumn}` ELSE ({$iiQtyExpr} * {$iiPriceExpr}) END)"
                : "SUM({$iiQtyExpr} * {$iiPriceExpr})";
            $iiDateColumn = ozie_dist_report_has($invoiceCols, 'invoice_date') ? 'invoice_date' : (ozie_dist_report_has($invoiceCols, 'created_at') ? 'created_at' : null);
            $iiDateSql = $iiDateColumn ? ozie_dist_report_period_sql('i', $iiDateColumn, $period) : '';
            $fastestProducts = ozie_dist_report_query($db,
                "SELECT p.id AS product_id, p.name AS product_name,
                        " . (ozie_dist_report_has($productCols, 'category_id') ? 'p.category_id' : 'NULL') . " AS category_id,
                        SUM({$iiQtyExpr}) AS total_quantity,
                        {$iiRevenueExpr} AS total_revenue,
                        COUNT(DISTINCT i.id) AS order_count
                 FROM invoice_items ii
                 INNER JOIN invoices i ON i.id = ii.invoice_id
                 INNER JOIN products p ON p.id = ii.product_id
                 WHERE {$invoiceScopeSql}{$iiDateSql}
                 GROUP BY p.id, p.name" . (ozie_dist_report_has($productCols, 'category_id') ? ', p.category_id' : '') . "
                 HAVING total_quantity > 0
                 ORDER BY total_quantity DESC, total_revenue DESC
                 LIMIT {$limit}",
                $invoiceScopeParams
            );
            $topProductIds = array_values(array_filter(array_map(static function ($row) { return (int)($row['product_id'] ?? 0); }, $fastestProducts)));
        }
    }
}

// Monthly sales, restricted to this distributor's own retailer orders.
$monthlySales = [];
if ($orderDateColumn !== 'id') {
    $monthlySales = ozie_dist_report_query($db,
        "SELECT DATE_FORMAT(ro.`{$orderDateColumn}`, '%Y-%m') AS month_key,
                COALESCE(SUM(ro.total),0) AS total_sales,
                COUNT(DISTINCT ro.id) AS order_count
         FROM retailer_orders ro
         WHERE {$orderScopeSql}{$orderDateSql}{$orderStatusSql}
         GROUP BY DATE_FORMAT(ro.`{$orderDateColumn}`, '%Y-%m')
         ORDER BY month_key ASC",
        $orderScopeParams
    );
}

// Monthly product sales for products already returned in the scoped top-products list.
$productMonthlySales = [];
if ($detailTable && $qtyColumn && $topProductIds && $orderDateColumn !== 'id') {
    $idList = implode(',', array_map('intval', $topProductIds));
    $revenueMonthlyExpr = $lineTotalColumn
        ? "SUM(CASE WHEN od.`{$lineTotalColumn}` IS NOT NULL THEN od.`{$lineTotalColumn}` ELSE (COALESCE(od.`{$qtyColumn}`,0) * " . ($priceColumn ? "COALESCE(od.`{$priceColumn}`,0)" : '0') . ") END)"
        : "SUM(COALESCE(od.`{$qtyColumn}`,0) * " . ($priceColumn ? "COALESCE(od.`{$priceColumn}`,0)" : '0') . ')';
    $productMonthlySales = ozie_dist_report_query($db,
        "SELECT DATE_FORMAT(ro.`{$orderDateColumn}`, '%Y-%m') AS month_key,
                p.id AS product_id, p.name AS product_name,
                SUM(COALESCE(od.`{$qtyColumn}`,0)) AS quantity,
                {$revenueMonthlyExpr} AS revenue
         FROM `{$detailTable}` od
         INNER JOIN retailer_orders ro ON ro.id=od.order_id
         INNER JOIN products p ON p.id=od.product_id
         WHERE {$orderScopeSql}{$orderDateSql}{$orderStatusSql} AND p.id IN ({$idList})
         GROUP BY month_key, p.id, p.name
         ORDER BY month_key ASC, revenue DESC",
        $orderScopeParams
    );
}


// Monthly product chart fallback for legacy installations using invoice_items.
if (!$productMonthlySales && $topProductIds && $invoiceCols && $hasInvoiceScope && ozie_dist_report_table_exists($db, 'invoice_items')) {
    $iiColsMonthly = ozie_dist_report_columns($db, 'invoice_items');
    if (ozie_dist_report_has($iiColsMonthly, 'invoice_id') && ozie_dist_report_has($iiColsMonthly, 'product_id')) {
        $iiQtyMonthly = null;
        foreach (['quantity', 'product_quantity', 'qty'] as $candidate) if (ozie_dist_report_has($iiColsMonthly, $candidate)) { $iiQtyMonthly = $candidate; break; }
        $iiPriceMonthly = null;
        foreach (['price', 'product_price', 'unit_price'] as $candidate) if (ozie_dist_report_has($iiColsMonthly, $candidate)) { $iiPriceMonthly = $candidate; break; }
        $iiTotalMonthly = null;
        foreach (['total_price', 'line_total', 'product_totalprice', 'subtotal'] as $candidate) if (ozie_dist_report_has($iiColsMonthly, $candidate)) { $iiTotalMonthly = $candidate; break; }
        $iiDateMonthly = ozie_dist_report_has($invoiceCols, 'invoice_date') ? 'invoice_date' : (ozie_dist_report_has($invoiceCols, 'created_at') ? 'created_at' : null);
        if ($iiQtyMonthly && $iiDateMonthly) {
            $iiQtyExprMonthly = "COALESCE(ii.`{$iiQtyMonthly}`,0)";
            $iiPriceExprMonthly = $iiPriceMonthly ? "COALESCE(ii.`{$iiPriceMonthly}`,0)" : '0';
            $iiRevenueExprMonthly = $iiTotalMonthly
                ? "SUM(CASE WHEN ii.`{$iiTotalMonthly}` IS NOT NULL THEN ii.`{$iiTotalMonthly}` ELSE ({$iiQtyExprMonthly} * {$iiPriceExprMonthly}) END)"
                : "SUM({$iiQtyExprMonthly} * {$iiPriceExprMonthly})";
            $idListMonthly = implode(',', array_map('intval', $topProductIds));
            $iiDateFilterMonthly = ozie_dist_report_period_sql('i', $iiDateMonthly, $period);
            $productMonthlySales = ozie_dist_report_query($db,
                "SELECT DATE_FORMAT(i.`{$iiDateMonthly}`, '%Y-%m') AS month_key,
                        p.id AS product_id, p.name AS product_name,
                        SUM({$iiQtyExprMonthly}) AS quantity,
                        {$iiRevenueExprMonthly} AS revenue
                 FROM invoice_items ii
                 INNER JOIN invoices i ON i.id=ii.invoice_id
                 INNER JOIN products p ON p.id=ii.product_id
                 WHERE {$invoiceScopeSql}{$iiDateFilterMonthly} AND p.id IN ({$idListMonthly})
                 GROUP BY month_key, p.id, p.name
                 ORDER BY month_key ASC, revenue DESC",
                $invoiceScopeParams
            );
        }
    }
}

// Salesman performance is derived only from salesmen who have orders in this distributor scope.
$topSalesmen = [];
$salesforceSummary = ['total_salesmen' => 0, 'total_salesman_orders' => 0, 'total_salesman_revenue' => 0.0, 'total_visits' => 0, 'today_visits' => 0, 'fresh_order_visits' => 0, 'collection_visits' => 0, 'total_collection' => 0.0, 'cash_collection' => 0.0, 'cheque_collection' => 0.0];
if (ozie_dist_report_has($orderCols, 'salesman_id')) {
    $salesmanOrderRows = ozie_dist_report_query($db,
        "SELECT ro.salesman_id AS salesman_user_id,
                COUNT(DISTINCT ro.id) AS total_orders,
                COUNT(DISTINCT ro.user_id) AS unique_customers,
                COALESCE(SUM(ro.total),0) AS total_revenue,
                COALESCE(AVG(ro.total),0) AS average_order_value
         FROM retailer_orders ro
         WHERE {$orderScopeSql}{$orderDateSql}{$orderStatusSql}
           AND ro.salesman_id IS NOT NULL AND ro.salesman_id > 0
         GROUP BY ro.salesman_id
         ORDER BY total_revenue DESC
         LIMIT {$limit}",
        $orderScopeParams
    );
    $salesmanIds = array_values(array_unique(array_filter(array_map(static function ($row) { return (int)($row['salesman_user_id'] ?? 0); }, $salesmanOrderRows))));
    $profileMap = [];
    if ($salesmanIds && ozie_dist_report_table_exists($db, 'salesman')) {
        $smCols = ozie_dist_report_columns($db, 'salesman');
        if (ozie_dist_report_has($smCols, 'user_id')) {
            $fields = ['user_id'];
            foreach (['name', 'email', 'mobile', 'status'] as $field) if (ozie_dist_report_has($smCols, $field)) $fields[] = "MAX(`{$field}`) AS `{$field}`";
            $idPlaceholders = implode(',', array_fill(0, count($salesmanIds), '?'));
            $profiles = ozie_dist_report_query($db,
                'SELECT ' . implode(', ', $fields) . " FROM salesman WHERE user_id IN ({$idPlaceholders}) GROUP BY user_id",
                $salesmanIds
            );
            foreach ($profiles as $profile) $profileMap[(int)$profile['user_id']] = $profile;
        }
    }
    $visitMap = [];
    if ($salesmanIds && ozie_dist_report_table_exists($db, 'salesman_visits')) {
        $visitCols = ozie_dist_report_columns($db, 'salesman_visits');
        if (ozie_dist_report_has($visitCols, 'salesman_id') && ozie_dist_report_has($visitCols, 'retailer_id')) {
            [$visitRetailerScopeSql, $visitRetailerScopeParams, $visitRetailerScopeOk] = ozie_dist_report_retailer_scope($db, 'sv.retailer_id', $userId, $distributorId);
            $visitDateCol = ozie_dist_report_has($visitCols, 'visit_date') ? 'visit_date' : null;
            $visitDateFilter = ($visitDateCol && $period !== 100) ? " AND sv.`{$visitDateCol}` >= DATE_SUB(CURDATE(), INTERVAL {$period} MONTH)" : '';
            $visitRows = $visitRetailerScopeOk ? ozie_dist_report_query($db,
                "SELECT sv.salesman_id,
                        COUNT(*) AS total_visits,
                        COUNT(CASE WHEN DATE(" . ($visitDateCol ? "sv.`{$visitDateCol}`" : 'NOW()') . ") = CURDATE() THEN 1 END) AS today_visits,
                        " . (ozie_dist_report_has($visitCols, 'visit_purpose') ? "COUNT(CASE WHEN sv.visit_purpose='fresh_order' THEN 1 END)" : '0') . " AS fresh_order_visits,
                        " . (ozie_dist_report_has($visitCols, 'visit_purpose') ? "COUNT(CASE WHEN sv.visit_purpose='collection' THEN 1 END)" : '0') . " AS collection_visits,
                        " . (ozie_dist_report_has($visitCols, 'amount') ? "COALESCE(SUM(CASE WHEN " . (ozie_dist_report_has($visitCols, 'visit_purpose') ? "sv.visit_purpose='collection'" : '1=1') . " THEN sv.amount ELSE 0 END),0)" : '0') . " AS total_collection,
                        " . (ozie_dist_report_has($visitCols, 'collection_type') && ozie_dist_report_has($visitCols, 'amount') ? "COALESCE(SUM(CASE WHEN sv.collection_type='cash' THEN sv.amount ELSE 0 END),0)" : '0') . " AS cash_collection,
                        " . (ozie_dist_report_has($visitCols, 'collection_type') && ozie_dist_report_has($visitCols, 'amount') ? "COALESCE(SUM(CASE WHEN sv.collection_type='cheque' THEN sv.amount ELSE 0 END),0)" : '0') . " AS cheque_collection
                 FROM salesman_visits sv
                 WHERE sv.salesman_id IN ({$idPlaceholders}) AND {$visitRetailerScopeSql}{$visitDateFilter}
                 GROUP BY sv.salesman_id",
                array_merge($salesmanIds, $visitRetailerScopeParams)
            ) : [];
            foreach ($visitRows as $visit) $visitMap[(int)$visit['salesman_id']] = $visit;
        } else {
            ozie_dist_report_warn('Salesman visit metrics are unavailable because visits cannot be linked to an assigned retailer.');
        }
    }
    foreach ($salesmanOrderRows as $row) {
        $sid = (int)$row['salesman_user_id'];
        $profile = $profileMap[$sid] ?? [];
        $visits = $visitMap[$sid] ?? [];
        $topSalesmen[] = [
            'salesman_user_id' => $sid,
            'salesman_name' => $profile['name'] ?? ('Salesman #' . $sid),
            'email' => $profile['email'] ?? null,
            'mobile' => $profile['mobile'] ?? null,
            'status' => $profile['status'] ?? null,
            'total_orders' => (int)$row['total_orders'],
            'unique_customers' => (int)$row['unique_customers'],
            'total_revenue' => (float)$row['total_revenue'],
            'average_order_value' => (float)$row['average_order_value'],
            'total_visits' => (int)($visits['total_visits'] ?? 0),
            'today_visits' => (int)($visits['today_visits'] ?? 0),
            'fresh_order_visits' => (int)($visits['fresh_order_visits'] ?? 0),
            'collection_visits' => (int)($visits['collection_visits'] ?? 0),
            'total_collection' => (float)($visits['total_collection'] ?? 0),
            'cash_collection' => (float)($visits['cash_collection'] ?? 0),
            'cheque_collection' => (float)($visits['cheque_collection'] ?? 0),
        ];
    }
    $salesmanCountRow = ozie_dist_report_one($db,
        "SELECT COUNT(DISTINCT ro.salesman_id) AS total_salesmen,
                COUNT(DISTINCT ro.id) AS total_salesman_orders,
                COALESCE(SUM(ro.total),0) AS total_salesman_revenue
         FROM retailer_orders ro
         WHERE {$orderScopeSql}{$orderDateSql}{$orderStatusSql} AND ro.salesman_id IS NOT NULL AND ro.salesman_id > 0",
        $orderScopeParams
    );
    $salesforceSummary['total_salesmen'] = (int)($salesmanCountRow['total_salesmen'] ?? count($salesmanIds));
    $salesforceSummary['total_salesman_orders'] = (int)($salesmanCountRow['total_salesman_orders'] ?? 0);
    $salesforceSummary['total_salesman_revenue'] = (float)($salesmanCountRow['total_salesman_revenue'] ?? 0);
    if (ozie_dist_report_table_exists($db, 'salesman_visits')) {
        $visitCols = ozie_dist_report_columns($db, 'salesman_visits');
        if (ozie_dist_report_has($visitCols, 'salesman_id') && ozie_dist_report_has($visitCols, 'retailer_id')) {
            [$visitRetailerScopeSql, $visitRetailerScopeParams, $visitRetailerScopeOk] = ozie_dist_report_retailer_scope($db, 'sv.retailer_id', $userId, $distributorId);
            $visitDateFilter = (ozie_dist_report_has($visitCols, 'visit_date') && $period !== 100) ? " AND sv.visit_date >= DATE_SUB(CURDATE(), INTERVAL {$period} MONTH)" : '';
            $salesforceRow = $visitRetailerScopeOk ? ozie_dist_report_one($db,
                "SELECT COUNT(*) AS total_visits,
                        COUNT(CASE WHEN DATE(" . (ozie_dist_report_has($visitCols, 'visit_date') ? 'sv.visit_date' : 'NOW()') . ")=CURDATE() THEN 1 END) AS today_visits,
                        " . (ozie_dist_report_has($visitCols, 'visit_purpose') ? "COUNT(CASE WHEN sv.visit_purpose='fresh_order' THEN 1 END)" : '0') . " AS fresh_order_visits,
                        " . (ozie_dist_report_has($visitCols, 'visit_purpose') ? "COUNT(CASE WHEN sv.visit_purpose='collection' THEN 1 END)" : '0') . " AS collection_visits,
                        " . (ozie_dist_report_has($visitCols, 'amount') ? "COALESCE(SUM(CASE WHEN " . (ozie_dist_report_has($visitCols, 'visit_purpose') ? "sv.visit_purpose='collection'" : '1=1') . " THEN sv.amount ELSE 0 END),0)" : '0') . " AS total_collection,
                        " . (ozie_dist_report_has($visitCols, 'collection_type') && ozie_dist_report_has($visitCols, 'amount') ? "COALESCE(SUM(CASE WHEN sv.collection_type='cash' THEN sv.amount ELSE 0 END),0)" : '0') . " AS cash_collection,
                        " . (ozie_dist_report_has($visitCols, 'collection_type') && ozie_dist_report_has($visitCols, 'amount') ? "COALESCE(SUM(CASE WHEN sv.collection_type='cheque' THEN sv.amount ELSE 0 END),0)" : '0') . " AS cheque_collection
                 FROM salesman_visits sv
                 WHERE sv.salesman_id IN (
                     SELECT DISTINCT ro_salesforce.salesman_id FROM retailer_orders ro_salesforce
                     WHERE {$orderScopeSql}{$orderDateSql}{$orderStatusSql}
                       AND ro_salesforce.salesman_id IS NOT NULL AND ro_salesforce.salesman_id > 0
                 ) AND {$visitRetailerScopeSql}{$visitDateFilter}",
                array_merge($orderScopeParams, $visitRetailerScopeParams)
            ) : [];
            if ($salesforceRow) $salesforceSummary = array_merge($salesforceSummary, $salesforceRow, ['total_salesmen' => (int)($salesmanCountRow['total_salesmen'] ?? count($salesmanIds))]);
        } else {
            ozie_dist_report_warn('Salesforce visit totals are unavailable because visits cannot be linked to an assigned retailer.');
        }
    }
}


// Monthly salesman orders and visit/collection trends for retailers assigned to this distributor.
$monthlySalesmanPerformance = [];
$monthlySalesmanOrders = [];
$monthlySalesmanVisits = [];
if (ozie_dist_report_has($orderCols, 'salesman_id') && $orderDateColumn !== 'id') {
    [$smOrderScopeSql, $smOrderScopeParams] = ozie_dist_report_order_scope($db, 'ro_sm_month', $userId, $distributorId);
    $monthlySalesmanOrders = ozie_dist_report_query($db,
        "SELECT DATE_FORMAT(ro_sm_month.`{$orderDateColumn}`, '%Y-%m') AS month_key,
                COUNT(DISTINCT ro_sm_month.id) AS total_orders,
                COALESCE(SUM(ro_sm_month.total),0) AS total_revenue
         FROM retailer_orders ro_sm_month
         WHERE {$smOrderScopeSql}" . ozie_dist_report_period_sql('ro_sm_month', $orderDateColumn, $period) . "
           AND ro_sm_month.salesman_id IS NOT NULL AND ro_sm_month.salesman_id > 0
         GROUP BY month_key ORDER BY month_key ASC",
        $smOrderScopeParams
    );
}
if (ozie_dist_report_table_exists($db, 'salesman_visits')) {
    $visitMonthlyCols = ozie_dist_report_columns($db, 'salesman_visits');
    if (ozie_dist_report_has($visitMonthlyCols, 'salesman_id') && ozie_dist_report_has($visitMonthlyCols, 'retailer_id') && ozie_dist_report_has($visitMonthlyCols, 'visit_date')) {
        [$visitMonthlyRetailerScope, $visitMonthlyRetailerParams, $visitMonthlyScopeOk] = ozie_dist_report_retailer_scope($db, 'sv_month.retailer_id', $userId, $distributorId);
        [$smVisitOrderScope, $smVisitOrderParams] = ozie_dist_report_order_scope($db, 'ro_sm_visit', $userId, $distributorId);
        if ($visitMonthlyScopeOk) {
            $monthlyVisitPeriodSql = ozie_dist_report_period_sql('sv_month', 'visit_date', $period);
            $monthlySalesmanVisits = ozie_dist_report_query($db,
                "SELECT DATE_FORMAT(sv_month.visit_date, '%Y-%m') AS month_key,
                        COUNT(*) AS total_visits,
                        " . (ozie_dist_report_has($visitMonthlyCols, 'visit_purpose') ? "COUNT(CASE WHEN sv_month.visit_purpose='fresh_order' THEN 1 END)" : '0') . " AS fresh_order_visits,
                        " . (ozie_dist_report_has($visitMonthlyCols, 'visit_purpose') ? "COUNT(CASE WHEN sv_month.visit_purpose='collection' THEN 1 END)" : '0') . " AS collection_visits,
                        " . (ozie_dist_report_has($visitMonthlyCols, 'amount') ? "COALESCE(SUM(CASE WHEN " . (ozie_dist_report_has($visitMonthlyCols, 'visit_purpose') ? "sv_month.visit_purpose='collection'" : '1=1') . " THEN sv_month.amount ELSE 0 END),0)" : '0') . " AS total_collection
                 FROM salesman_visits sv_month
                 WHERE sv_month.salesman_id IN (
                     SELECT DISTINCT ro_sm_visit.salesman_id FROM retailer_orders ro_sm_visit
                     WHERE {$smVisitOrderScope} AND ro_sm_visit.salesman_id IS NOT NULL AND ro_sm_visit.salesman_id > 0
                 )
                   AND {$visitMonthlyRetailerScope}{$monthlyVisitPeriodSql}
                 GROUP BY month_key ORDER BY month_key ASC",
                array_merge($smVisitOrderParams, $visitMonthlyRetailerParams)
            );
        }
    }
}
$monthlySalesmanOrdersByMonth = [];
foreach ($monthlySalesmanOrders as $row) $monthlySalesmanOrdersByMonth[(string)$row['month_key']] = $row;
$monthlySalesmanVisitsByMonth = [];
foreach ($monthlySalesmanVisits as $row) $monthlySalesmanVisitsByMonth[(string)$row['month_key']] = $row;
$allSalesmanMonths = array_values(array_unique(array_merge(array_keys($monthlySalesmanOrdersByMonth), array_keys($monthlySalesmanVisitsByMonth))));
sort($allSalesmanMonths);
foreach ($allSalesmanMonths as $monthKey) {
    $orderRow = $monthlySalesmanOrdersByMonth[$monthKey] ?? [];
    $visitRow = $monthlySalesmanVisitsByMonth[$monthKey] ?? [];
    $monthlySalesmanPerformance[] = [
        'month' => $monthKey,
        'label' => date('M Y', strtotime($monthKey . '-01')),
        'total_orders' => (int)($orderRow['total_orders'] ?? 0),
        'total_revenue' => (float)($orderRow['total_revenue'] ?? 0),
        'total_visits' => (int)($visitRow['total_visits'] ?? 0),
        'fresh_order_visits' => (int)($visitRow['fresh_order_visits'] ?? 0),
        'collection_visits' => (int)($visitRow['collection_visits'] ?? 0),
        'total_collection' => (float)($visitRow['total_collection'] ?? 0),
    ];
}

// Campaigns are returned only if the campaign record explicitly belongs to this distributor.
$topCampaigns = [];
$campaignCols = ozie_dist_report_columns($db, 'banner_campaigns');
if ($campaignCols && ozie_dist_report_has($campaignCols, 'distributor_id')) {
    $campaignDateSql = (ozie_dist_report_has($campaignCols, 'start_date') && $period !== 100) ? " AND bc.start_date >= DATE_SUB(CURDATE(), INTERVAL {$period} MONTH)" : '';
    $campaignStatusSql = ozie_dist_report_has($campaignCols, 'status') ? " AND LOWER(COALESCE(bc.status,''))='active'" : '';
    $campaignFields = ['bc.id'];
    foreach (['banner_type', 'start_date', 'end_date', 'total_cost', 'status'] as $field) if (ozie_dist_report_has($campaignCols, $field)) $campaignFields[] = "bc.`{$field}`";
    $topCampaigns = ozie_dist_report_query($db,
        'SELECT ' . implode(', ', $campaignFields) . " FROM banner_campaigns bc WHERE bc.distributor_id IN (?, ?){$campaignStatusSql}{$campaignDateSql} ORDER BY bc.id DESC LIMIT {$limit}",
        [$userId, $distributorId]
    );
} else {
    ozie_dist_report_warn('Campaigns are not included because this database does not store an explicit distributor owner on banner_campaigns.');
}

// Normalize numeric values returned from aggregate queries.
$summaryData = [
    'total_orders' => (int)($summary['total_orders'] ?? 0),
    'total_sales' => (float)($summary['total_sales'] ?? 0),
    'average_order_value' => (float)($summary['average_order_value'] ?? 0),
    'retailers_served' => (int)($summary['retailers_served'] ?? 0),
    'pending_invoices' => (int)($pendingSummary['pending_invoices'] ?? 0),
    'outstanding_amount' => (float)($pendingSummary['outstanding_amount'] ?? 0),
    'top_retailers_count' => count($topRetailersSales),
    'top_products_count' => count($fastestProducts),
    'total_salesman_orders' => (int)($salesforceSummary['total_salesman_orders'] ?? 0),
    'total_salesman_revenue' => (float)($salesforceSummary['total_salesman_revenue'] ?? 0),
];

$monthLabels = [];
$monthlySalesData = [];
$monthlyOutstandingByKey = [];
foreach ($monthlyOutstanding as $row) $monthlyOutstandingByKey[(string)$row['month_key']] = (float)$row['outstanding_amount'];
$monthlySalesVsOutstanding = [];
foreach ($monthlySales as $row) {
    $key = (string)$row['month_key'];
    $label = date('M Y', strtotime($key . '-01'));
    $monthLabels[] = $label;
    $monthlySalesData[] = (float)$row['total_sales'];
    $monthlySalesVsOutstanding[] = [
        'month' => $key,
        'label' => $label,
        'sales' => (float)$row['total_sales'],
        'orders' => (int)$row['order_count'],
        'outstanding' => (float)($monthlyOutstandingByKey[$key] ?? 0),
    ];
}

$warnings = array_values(array_unique($GLOBALS['__ozie_distributor_report_warnings']));

ok([
    'distributor' => [
        'id' => $distributorId,
        'user_id' => $userId,
        'name' => $distributorName,
        'city' => $dist['city'] ?? null,
        'state' => $dist['state'] ?? null,
    ],
    'filters' => [
        'period' => $periodInput,
        'period_label' => $periodLabel,
        'limit' => $limit,
    ],
    'summary' => $summaryData,
    'top_retailers_by_sales' => array_map(static function ($row) {
        return [
            'retailer_user_id' => (int)$row['retailer_user_id'],
            'retailer_name' => (string)$row['retailer_name'],
            'city' => $row['city'] ?: null,
            'total_sales' => (float)$row['total_sales'],
            'order_count' => (int)$row['order_count'],
            'average_order_value' => (float)$row['average_order_value'],
        ];
    }, $topRetailersSales),
    'top_retailers_by_outstanding' => array_map(static function ($row) {
        return [
            'retailer_user_id' => (int)$row['retailer_user_id'],
            'retailer_name' => (string)$row['retailer_name'],
            'city' => $row['city'] ?: null,
            'outstanding_amount' => (float)$row['outstanding_amount'],
            'unpaid_invoices' => (int)$row['unpaid_invoices'],
        ];
    }, $topRetailersOutstanding),
    'fastest_selling_products' => array_map(static function ($row) {
        return [
            'product_id' => (int)$row['product_id'],
            'product_name' => (string)$row['product_name'],
            'category_id' => $row['category_id'] !== null ? (int)$row['category_id'] : null,
            'total_quantity' => (float)$row['total_quantity'],
            'total_revenue' => (float)$row['total_revenue'],
            'order_count' => (int)$row['order_count'],
        ];
    }, $fastestProducts),
    'monthly_sales' => [
        'labels' => $monthLabels,
        'values' => $monthlySalesData,
    ],
    'monthly_sales_vs_outstanding' => $monthlySalesVsOutstanding,
    'product_monthly_sales' => $productMonthlySales,
    'monthly_salesman_performance' => $monthlySalesmanPerformance,
    'salesforce_summary' => [
        'total_salesmen' => (int)($salesforceSummary['total_salesmen'] ?? 0),
        'total_salesman_orders' => (int)($salesforceSummary['total_salesman_orders'] ?? 0),
        'total_salesman_revenue' => (float)($salesforceSummary['total_salesman_revenue'] ?? 0),
        'total_visits' => (int)($salesforceSummary['total_visits'] ?? 0),
        'today_visits' => (int)($salesforceSummary['today_visits'] ?? 0),
        'fresh_order_visits' => (int)($salesforceSummary['fresh_order_visits'] ?? 0),
        'collection_visits' => (int)($salesforceSummary['collection_visits'] ?? 0),
        'total_collection' => (float)($salesforceSummary['total_collection'] ?? 0),
        'cash_collection' => (float)($salesforceSummary['cash_collection'] ?? 0),
        'cheque_collection' => (float)($salesforceSummary['cheque_collection'] ?? 0),
    ],
    'top_salesmen' => $topSalesmen,
    'top_campaigns' => $topCampaigns,
    'data_warnings' => $warnings,
    'meta' => [
        'generated_at' => date('c'),
        'timezone' => 'Asia/Kolkata',
        'records_limit' => $limit,
        'scope' => 'authenticated_distributor_only',
    ],
], 'Distributor reports loaded successfully.');
