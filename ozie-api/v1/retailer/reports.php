<?php
if (!defined('OZIE_API')) {
    http_response_code(403);
    header('Content-Type: application/json; charset=utf-8');
    header('X-Content-Type-Options: nosniff');
    echo '{"success":false,"message":"Direct access is not permitted.","data":null,"errors":null}';
    exit;
}

if (!function_exists('ok')) {
    function ok($data = null, $msg = 'OK') { http_response_code(200); header('Content-Type: application/json; charset=utf-8'); echo json_encode(['success'=>true, 'message'=>$msg, 'data'=>$data, 'errors'=>null], JSON_UNESCAPED_UNICODE|JSON_UNESCAPED_SLASHES|JSON_INVALID_UTF8_SUBSTITUTE); exit; }
}
if (!function_exists('fail')) {
    function fail($msg = 'Error', $code = 400) { http_response_code($code); header('Content-Type: application/json; charset=utf-8'); echo json_encode(['success'=>false, 'message'=>$msg, 'data'=>null, 'errors'=>null], JSON_UNESCAPED_UNICODE|JSON_UNESCAPED_SLASHES|JSON_INVALID_UTF8_SUBSTITUTE); exit; }
}

$db = null;
if (function_exists('db')) { try { $db = db(); } catch (\Throwable $e) {} }
if (!$db && isset($GLOBALS['conn'])) $db = $GLOBALS['conn'];
if (!$db) { $siteRoot = dirname(__DIR__, 3); if (file_exists($siteRoot.'/db.php')) { @include_once $siteRoot.'/db.php'; $db = $conn ?? ($con ?? null); } }

function reports_query($db, $sql, $params = []) {
    if (!$db) return [];
    try {
        if ($db instanceof PDO) { $st=$db->prepare($sql); $st->execute($params); return $st->fetchAll(PDO::FETCH_ASSOC) ?: []; }
        if ($db instanceof mysqli) {
            if (!$params) { $res=$db->query($sql); return ($res instanceof mysqli_result) ? ($res->fetch_all(MYSQLI_ASSOC) ?: []) : []; }
            $st=$db->prepare($sql); if (!$st) return [];
            if ($params) { $types=''; $vals=[]; foreach($params as $v){$types .= is_int($v) ? 'i' : (is_float($v) ? 'd' : 's'); $vals[]=$v;} $st->bind_param($types, ...$vals); }
            if (!$st->execute()) return [];
            $res=$st->get_result(); return $res ? ($res->fetch_all(MYSQLI_ASSOC) ?: []) : [];
        }
    } catch (\Throwable $e) { error_log('[ozie-reports] '.$e->getMessage()); }
    return [];
}
function reports_one($db, $sql, $params = []) { $r=reports_query($db,$sql,$params); return $r[0] ?? null; }
function reports_columns($db, $table) {
    $out=[];
    if (!preg_match('/^[a-zA-Z0-9_]+$/',$table)) return $out;
    foreach (reports_query($db, "SHOW COLUMNS FROM `{$table}`") as $r) if (!empty($r['Field'])) $out[]=$r['Field'];
    return $out;
}

$user = require_auth();
$userId = (int)($user['id'] ?? 0);
$userType = strtolower(trim($user['user_type'] ?? ''));
if ($userId <= 0) fail('Auth required.', 401);
if ($userType !== 'retailer') {
    if (reports_one($db, "SELECT id FROM retailer WHERE user_id = ? LIMIT 1", [$userId])) $userType='retailer';
    else fail('Retailer access required.',403);
}

// Resolve the authenticated user's retailer profile and the same manufacturer
// assignments used by the website's resolveRetailerContext() helper.
$retailerColumns = reports_columns($db, 'retailer');
$retailerSelect = ['id'];
if (in_array('manufacturer_id', $retailerColumns, true)) $retailerSelect[] = 'manufacturer_id';
if (in_array('distributor_id', $retailerColumns, true)) $retailerSelect[] = 'distributor_id';
$retailer = reports_one($db,
    "SELECT " . implode(',', array_map(static function($c){ return '`'.$c.'`'; }, $retailerSelect)) . " FROM retailer WHERE user_id = ? LIMIT 1",
    [$userId]
);
$retailerId = (int)($retailer['id'] ?? 0);
if ($retailerId <= 0) fail('Retailer profile not found.', 404);

$manufacturerIds = [];
// The retailer profile's direct manufacturer assignment is a valid fallback.
$profileManufacturerId = (int)($retailer['manufacturer_id'] ?? 0);
if ($profileManufacturerId > 0) $manufacturerIds[] = $profileManufacturerId;

// Website checks mappings against both retailer.id and users.id. Match that
// behaviour because some installations contain legacy rows keyed by either ID.
$mappingColumns = reports_columns($db, 'ozie_retailer_mappings');
if ($mappingColumns && in_array('retailer_id', $mappingColumns, true) && in_array('manufacturer_id', $mappingColumns, true)) {
    $hasStatus = in_array('status', $mappingColumns, true);
    $mappingSql = "SELECT DISTINCT manufacturer_id FROM ozie_retailer_mappings WHERE retailer_id IN (?, ?) AND manufacturer_id > 0";
    if ($hasStatus) $mappingSql .= " AND status = 'active'";
    $mappingRows = reports_query($db, $mappingSql, [$retailerId, $userId]);
    foreach ($mappingRows as $row) {
        $mid = (int)($row['manufacturer_id'] ?? 0);
        if ($mid > 0) $manufacturerIds[] = $mid;
    }
}
$manufacturerIds = array_values(array_unique(array_filter(array_map('intval', $manufacturerIds), static function($id){ return $id > 0; })));

// Match the website's authoritative distributor -> manufacturer resolution.
$distributorId = (int)($retailer['distributor_id'] ?? 0);
if ($distributorId > 0) {
    $distributorColumns = reports_columns($db, 'distributor');
    if (in_array('manufacturer_id', $distributorColumns, true)) {
        $distributorRow = reports_one($db, "SELECT manufacturer_id FROM distributor WHERE id = ? LIMIT 1", [$distributorId]);
        $distributorManufacturerId = (int)($distributorRow['manufacturer_id'] ?? 0);
        if ($distributorManufacturerId > 0) $manufacturerIds = [$distributorManufacturerId];
    }
}

$productColumns = reports_columns($db, 'products');
if ($manufacturerIds && in_array('manufacturer_id', $productColumns, true)) {
    $manufacturerFilter = ' AND p.manufacturer_id IN (' . implode(',', array_map('intval', $manufacturerIds)) . ') ';
} elseif ($manufacturerIds && in_array('manufacturer_code', $productColumns, true) && reports_columns($db, 'ozie_manufacturers')) {
    $manufacturerFilter = ' AND p.manufacturer_code IN (SELECT manufacturer_code FROM ozie_manufacturers WHERE id IN (' . implode(',', array_map('intval', $manufacturerIds)) . ')) ';
} else {
    // Fail closed: never leak products from manufacturers not provably assigned.
    $manufacturerFilter = ' AND 1=0 ';
}

// 1. Offers availed. Do not fabricate sample rows when the retailer has no offers.
$offers = reports_query($db, "SELECT o.*, COALESCE(p.name, 'Product') AS product_name FROM offers o LEFT JOIN products p ON o.product_id=p.id WHERE o.user_id=? ORDER BY o.applied_at DESC LIMIT 20", [$userId]);
$totOff = reports_one($db, "SELECT COUNT(*) AS cnt, COALESCE(SUM(savings_amount),0) AS sav FROM offers WHERE user_id=?", [$userId]) ?: ['cnt'=>0,'sav'=>0];

// 2. Top products, last 30 days. Use the real order-detail column names from
// the website schema (product_quantity/product_price/product_totalprice).
// Every branch keeps the assigned-manufacturer predicate on products.
$top = [];
$detailColumns = reports_columns($db, 'retailer_order_details');
if ($detailColumns && in_array('product_id', $detailColumns, true) && in_array('order_id', $detailColumns, true)) {
    $qtyColumn = null;
    foreach (['quantity', 'product_quantity', 'qty'] as $candidate) {
        if (in_array($candidate, $detailColumns, true)) { $qtyColumn = $candidate; break; }
    }
    $priceColumn = null;
    foreach (['unit_price', 'price', 'product_price'] as $candidate) {
        if (in_array($candidate, $detailColumns, true)) { $priceColumn = $candidate; break; }
    }
    $totalColumn = null;
    foreach (['line_total', 'product_totalprice', 'total_price', 'subtotal'] as $candidate) {
        if (in_array($candidate, $detailColumns, true)) { $totalColumn = $candidate; break; }
    }
    if ($qtyColumn !== null) {
        $qtyExpr = 'COALESCE(oi.`' . $qtyColumn . '`,0)';
        $unitExpr = $priceColumn !== null ? 'COALESCE(oi.`' . $priceColumn . '`,p.price,0)' : 'COALESCE(p.price,0)';
        $lineValueExpr = $totalColumn !== null
            ? 'SUM(CASE WHEN oi.`' . $totalColumn . '` IS NOT NULL THEN oi.`' . $totalColumn . '` ELSE (' . $qtyExpr . ' * ' . $unitExpr . ') END)'
            : 'SUM(' . $qtyExpr . ' * ' . $unitExpr . ')';
        $productNameExpr = in_array('product_name', $detailColumns, true)
            ? "COALESCE(NULLIF(oi.product_name,''),p.name)"
            : 'p.name';
        $top = reports_query($db, "SELECT p.id, {$productNameExpr} AS name, p.price,
                {$lineValueExpr} AS sales_value,
                SUM({$qtyExpr}) AS stock_sold,
                'Last 30 days' AS time_period
            FROM retailer_order_details oi
            INNER JOIN retailer_orders ro ON ro.id = oi.order_id
            INNER JOIN products p ON p.id = oi.product_id
            WHERE ro.user_id = ?
              AND ro.created_at >= DATE_SUB(CURDATE(), INTERVAL 30 DAY)
              {$manufacturerFilter}
            GROUP BY p.id, {$productNameExpr}, p.price
            ORDER BY sales_value DESC, stock_sold DESC
            LIMIT 10", [$userId]);
    }
}

// Compatibility fallback for installations that use retailer_order_items.
if (!$top) {
    $itemColumns = reports_columns($db, 'retailer_order_items');
    if ($itemColumns && in_array('product_id', $itemColumns, true) && in_array('order_id', $itemColumns, true)) {
        $qtyColumn = null;
        foreach (['quantity', 'product_quantity', 'qty'] as $candidate) {
            if (in_array($candidate, $itemColumns, true)) { $qtyColumn = $candidate; break; }
        }
        $priceColumn = null;
        foreach (['unit_price', 'price', 'product_price'] as $candidate) {
            if (in_array($candidate, $itemColumns, true)) { $priceColumn = $candidate; break; }
        }
        $totalColumn = null;
        foreach (['line_total', 'product_totalprice', 'total_price', 'subtotal'] as $candidate) {
            if (in_array($candidate, $itemColumns, true)) { $totalColumn = $candidate; break; }
        }
        if ($qtyColumn !== null) {
            $qtyExpr = 'COALESCE(oi.`' . $qtyColumn . '`,0)';
            $unitExpr = $priceColumn !== null ? 'COALESCE(oi.`' . $priceColumn . '`,p.price,0)' : 'COALESCE(p.price,0)';
            $lineValueExpr = $totalColumn !== null
                ? 'SUM(CASE WHEN oi.`' . $totalColumn . '` IS NOT NULL THEN oi.`' . $totalColumn . '` ELSE (' . $qtyExpr . ' * ' . $unitExpr . ') END)'
                : 'SUM(' . $qtyExpr . ' * ' . $unitExpr . ')';
            $top = reports_query($db, "SELECT p.id,p.name,p.price,{$lineValueExpr} AS sales_value,SUM({$qtyExpr}) AS stock_sold,'Last 30 days' AS time_period
                FROM retailer_order_items oi
                INNER JOIN retailer_orders ro ON ro.id=oi.order_id
                INNER JOIN products p ON p.id=oi.product_id
                WHERE ro.user_id=? AND ro.created_at >= DATE_SUB(CURDATE(), INTERVAL 30 DAY) {$manufacturerFilter}
                GROUP BY p.id,p.name,p.price ORDER BY sales_value DESC,stock_sold DESC LIMIT 10", [$userId]);
        }
    }
}

// Older installations may have invoice_items but no retailer_order_details.
if (!$top) {
    $invoiceItemColumns = reports_columns($db, 'invoice_items');
    $invoiceColumns = reports_columns($db, 'invoices');
    if ($invoiceItemColumns && $invoiceColumns && in_array('product_id', $invoiceItemColumns, true)
        && in_array('invoice_id', $invoiceItemColumns, true) && in_array('quantity', $invoiceItemColumns, true)
        && in_array('id', $invoiceColumns, true) && in_array('user_id', $invoiceColumns, true)) {
        $priceColumn = in_array('price', $invoiceItemColumns, true) ? 'ii.price' : 'p.price';
        $top = reports_query($db, "SELECT p.id,p.name,p.price,
                SUM(ii.quantity * COALESCE({$priceColumn},p.price,0)) AS sales_value,
                SUM(ii.quantity) AS stock_sold,'Last 30 days' AS time_period
            FROM invoice_items ii INNER JOIN invoices i ON i.id=ii.invoice_id
            INNER JOIN products p ON p.id=ii.product_id
            WHERE i.user_id=? AND i.invoice_date >= DATE_SUB(CURDATE(), INTERVAL 30 DAY) {$manufacturerFilter}
            GROUP BY p.id,p.name,p.price ORDER BY sales_value DESC,stock_sold DESC LIMIT 10", [$userId]);
    }
}

// Last compatibility source: product_sales_ledger (used by older imported orders).
if (!$top) {
    $ledgerColumns = reports_columns($db, 'product_sales_ledger');
    if ($ledgerColumns && in_array('retailer_id', $ledgerColumns, true)
        && in_array('sold_product_id', $ledgerColumns, true)
        && in_array('quantity_sold', $ledgerColumns, true)
        && in_array('total_amount', $ledgerColumns, true)) {
        $saleDateColumn = in_array('sale_date', $ledgerColumns, true) ? 'sale_date' : null;
        $dateFilter = $saleDateColumn ? " AND psl.`{$saleDateColumn}` >= DATE_SUB(CURDATE(), INTERVAL 30 DAY)" : '';
        $top = reports_query($db, "SELECT p.id,p.name,p.price,
                SUM(psl.total_amount) AS sales_value,
                SUM(psl.quantity_sold) AS stock_sold,'Last 30 days' AS time_period
            FROM product_sales_ledger psl
            INNER JOIN products p ON p.id=psl.sold_product_id
            WHERE psl.retailer_id IN (?,?) {$dateFilter} {$manufacturerFilter}
            GROUP BY p.id,p.name,p.price ORDER BY sales_value DESC,stock_sold DESC LIMIT 10", [$retailerId, $userId]);
    }
}

// 3. Sales totals. Real database values only; no demo/sample figures.
$sales = reports_one($db, "SELECT
    COALESCE(SUM(CASE WHEN created_at >= DATE_SUB(CURDATE(), INTERVAL 7 DAY) THEN total ELSE 0 END),0) AS sales_7d,
    COALESCE(SUM(CASE WHEN created_at >= DATE_SUB(CURDATE(), INTERVAL 15 DAY) THEN total ELSE 0 END),0) AS sales_15d,
    COALESCE(SUM(CASE WHEN created_at >= DATE_SUB(CURDATE(), INTERVAL 30 DAY) THEN total ELSE 0 END),0) AS sales_30d
    FROM retailer_orders WHERE user_id=?", [$userId]) ?: ['sales_7d'=>0,'sales_15d'=>0,'sales_30d'=>0];

// 4. Daily sales chart.
$chartRaw = reports_query($db, "SELECT DATE(created_at) AS dt,SUM(total) AS tot FROM retailer_orders WHERE user_id=? AND created_at >= DATE_SUB(CURDATE(), INTERVAL 30 DAY) GROUP BY DATE(created_at)", [$userId]);
$daily=[];
for($i=29;$i>=0;$i--) $daily[date('Y-m-d',strtotime("-$i days"))]=0;
foreach($chartRaw as $r) if(isset($daily[$r['dt']])) $daily[$r['dt']]=(float)$r['tot'];
$chartData=['labels'=>array_map(static function($d){return date('d M',strtotime($d));},array_keys($daily)),'data'=>array_values($daily)];

ok([
    'overview'=>[
        'total_offers_availed'=>(int)$totOff['cnt'],
        'total_money_saved'=>(float)$totOff['sav'],
        'sales_30_days'=>(float)$sales['sales_30d'],
        'sales_15_days'=>(float)$sales['sales_15d'],
        'sales_7_days'=>(float)$sales['sales_7d']
    ],
    'top_products'=>$top,
    'assigned_manufacturer_ids'=>$manufacturerIds,
    'recent_offers'=>$offers,
    'chart_data_30d'=>$chartData
], 'Report analytics loaded.');
