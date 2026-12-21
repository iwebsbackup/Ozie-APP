<?php
/**
 * Distributor order catalog — read-only view of manufacturer_inventory.
 * Mirrors distributor-order-products.php: all catalog statuses are visible,
 * but add-to-cart is allowed only for Available products with positive stock.
 */
if (!defined('OZIE_API')) fail('Direct access is not permitted.', 403);
require_once __DIR__ . '/../../core/distributor_order_helpers.php';
[$db, $user, $userId, $dist] = ozie_dist_order_context();
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'GET') fail('Method not allowed.', 405);

$page = max(1, (int)($_GET['page'] ?? 1));
$limit = max(1, min(50, (int)($_GET['limit'] ?? 15)));
$offset = ($page - 1) * $limit;
$search = trim((string)($_GET['search'] ?? $_GET['q'] ?? ''));
$categoryId = max(0, (int)($_GET['category_id'] ?? $_GET['cat'] ?? 0));
$brand = trim((string)($_GET['brand'] ?? ''));
$status = trim((string)($_GET['availability_status'] ?? $_GET['status'] ?? ''));
$availableOnly = filter_var($_GET['available_only'] ?? false, FILTER_VALIDATE_BOOLEAN);

$validStatuses = ['available', 'upcoming', 'unavailable', 'hidden'];
if ($status !== '' && !in_array(strtolower($status), $validStatuses, true)) {
    fail('Invalid availability_status filter.', 422, ['availability_status' => 'Use Available, Upcoming, Unavailable or Hidden.']);
}

$where = [];
$params = [];
$types = '';
if ($availableOnly) $where[] = "LOWER(COALESCE(mi.availability_status, 'available')) = 'available' AND COALESCE(mi.stock, 0) > 0";
if ($status !== '') { $where[] = 'LOWER(COALESCE(mi.availability_status, \'available\')) = ?'; $types .= 's'; $params[] = strtolower($status); }
if ($categoryId > 0) { $where[] = 'mi.category_id = ?'; $types .= 'i'; $params[] = $categoryId; }
if ($brand !== '') { $where[] = 'mi.brand = ?'; $types .= 's'; $params[] = $brand; }
if ($search !== '') {
    $where[] = '(mi.name LIKE ? OR mi.brand LIKE ? OR CAST(mi.id AS CHAR) LIKE ?)';
    $like = '%' . $search . '%';
    $types .= 'sss';
    array_push($params, $like, $like, $like);
}
$whereSql = $where ? (' WHERE ' . implode(' AND ', $where)) : '';

$count = $db->prepare('SELECT COUNT(*) AS total FROM manufacturer_inventory mi' . $whereSql);
if (!$count) fail('Unable to prepare catalog query.', 500);
if ($types !== '') ozie_dist_order_bind($count, $types, $params);
$count->execute();
$total = (int)($count->get_result()->fetch_assoc()['total'] ?? 0);
$count->close();

// The website adds manufacturer_id to manufacturer_inventory through its
// product-management setup. Keep the API compatible with older DB snapshots.
$inventoryColumns = [];
$colResult = $db->query('SHOW COLUMNS FROM manufacturer_inventory');
if ($colResult instanceof mysqli_result) {
    while ($col = $colResult->fetch_assoc()) $inventoryColumns[] = (string)$col['Field'];
    $colResult->free();
}
$hasManufacturerId = in_array('manufacturer_id', $inventoryColumns, true);
$manufacturerSelect = $hasManufacturerId ? 'mi.manufacturer_id' : 'NULL AS manufacturer_id';

$sql = "SELECT mi.id, mi.category_id, mi.name, mi.brand, mi.photo, mi.units,
               mi.packing_type, mi.unit_size, mi.price, mi.billing_case,
               mi.mrp_case, mi.mrp_bottle, mi.details, mi.stock, mi.availability_status,
               {$manufacturerSelect}, c.name AS category_name,
               COALESCE((SELECT SUM(dc.product_quantity) FROM distributor_cart dc WHERE dc.user_id = ? AND dc.product_id = mi.id), 0) AS cart_quantity
        FROM manufacturer_inventory mi
        LEFT JOIN category c ON c.id = mi.category_id
        {$whereSql}
        ORDER BY CASE LOWER(COALESCE(mi.availability_status, 'available'))
            WHEN 'available' THEN 1 WHEN 'upcoming' THEN 2 WHEN 'unavailable' THEN 3 WHEN 'hidden' THEN 4 ELSE 5 END,
            mi.id DESC
        LIMIT ?, ?";
$listParams = array_merge([$userId], $params, [$offset, $limit]);
$listTypes = 'i' . $types . 'ii';
$stmt = $db->prepare($sql);
if (!$stmt) fail('Unable to prepare catalog listing.', 500);
ozie_dist_order_bind($stmt, $listTypes, $listParams);
$stmt->execute();
$result = $stmt->get_result();
$rawProducts = $result->fetch_all(MYSQLI_ASSOC) ?: [];
$stmt->close();

// Optional manufacturer-name lookup used by admin-product.php cards.
$manufacturerNames = [];
$hasManufacturerTable = false;
$checkMfg = $db->query("SHOW TABLES LIKE 'ozie_manufacturers'");
if ($checkMfg instanceof mysqli_result) {
    $hasManufacturerTable = $checkMfg->num_rows > 0;
    $checkMfg->free();
}
if ($hasManufacturerTable) {
    $mfgResult = $db->query('SELECT id, manufacturer_name FROM ozie_manufacturers');
    if ($mfgResult instanceof mysqli_result) {
        while ($mfg = $mfgResult->fetch_assoc()) $manufacturerNames[(int)$mfg['id']] = (string)$mfg['manufacturer_name'];
        $mfgResult->free();
    }
}

$products = [];
foreach ($rawProducts as $p) {
    $billing = (float)($p['billing_case'] ?? 0);
    if ($billing <= 0) $billing = (float)($p['price'] ?? 0);
    $mrpCase = ozie_dist_order_calc_mrp_case($p, $billing);
    $availStatus = (string)($p['availability_status'] ?? 'Available');
    $stock = (int)($p['stock'] ?? 0);
    $canOrder = strtolower(trim($availStatus)) === 'available' && $stock > 0;
    $manufacturerId = (int)($p['manufacturer_id'] ?? 0);
    $products[] = [
        'id' => (int)$p['id'],
        'product_id' => (int)$p['id'],
        'manufacturer_id' => $manufacturerId > 0 ? $manufacturerId : null,
        'manufacturer_name' => $manufacturerNames[$manufacturerId] ?? null,
        'category_id' => (int)$p['category_id'],
        'category_name' => (string)($p['category_name'] ?? ''),
        'name' => (string)$p['name'],
        'brand' => (string)($p['brand'] ?? ''),
        'photo' => $p['photo'],
        'photo_url' => ozie_dist_order_photo_url($p['photo'] ?? null),
        'units_per_case' => max(1, (int)($p['units'] ?? 1)),
        'packing_type' => $p['packing_type'] ?? null,
        'unit_size' => $p['unit_size'] ?? null,
        'price' => round((float)($p['price'] ?? 0), 2),
        'billing_case' => round($billing, 2),
        'mrp_case' => round($mrpCase, 2),
        'details' => (string)($p['details'] ?? ''),
        'stock' => $stock,
        'availability_status' => $availStatus,
        'is_orderable' => $canOrder,
        'cart_quantity' => (int)($p['cart_quantity'] ?? 0),
        'available_to_add' => $canOrder ? max(0, $stock - (int)($p['cart_quantity'] ?? 0)) : 0,
    ];
}

$categories = [];
$categoryResult = $db->query("SELECT DISTINCT c.id, c.name FROM category c INNER JOIN manufacturer_inventory mi ON mi.category_id = c.id ORDER BY c.name ASC");
if ($categoryResult instanceof mysqli_result) {
    while ($row = $categoryResult->fetch_assoc()) $categories[] = ['id' => (int)$row['id'], 'name' => (string)$row['name']];
    $categoryResult->free();
}
if (!$categories) {
    $categoryResult = $db->query('SELECT DISTINCT category_id AS id FROM manufacturer_inventory WHERE category_id > 0 ORDER BY category_id ASC');
    if ($categoryResult instanceof mysqli_result) {
        while ($row = $categoryResult->fetch_assoc()) $categories[] = ['id' => (int)$row['id'], 'name' => 'Category ' . (int)$row['id']];
        $categoryResult->free();
    }
}
$brands = [];
$brandResult = $db->query("SELECT DISTINCT brand FROM manufacturer_inventory WHERE brand IS NOT NULL AND TRIM(brand) <> '' ORDER BY brand ASC");
if ($brandResult instanceof mysqli_result) {
    while ($row = $brandResult->fetch_assoc()) $brands[] = (string)$row['brand'];
    $brandResult->free();
}

ok([
    'catalog_type' => 'manufacturer_inventory',
    'products' => $products,
    'categories' => $categories,
    'brands' => $brands,
    'pagination' => ['page' => $page, 'limit' => $limit, 'total' => $total, 'total_pages' => (int)ceil($total / $limit)],
    'filters' => [
        'search' => $search,
        'category_id' => $categoryId ?: null,
        'brand' => $brand ?: null,
        'availability_status' => $status ?: null,
        'available_only' => $availableOnly,
    ],
    'rules' => [
        'catalog_shows_all_statuses' => true,
        'cart_add_allowed_only_when' => "availability_status = 'Available' AND stock > 0",
    ],
], 'Distributor order catalog loaded successfully.');
