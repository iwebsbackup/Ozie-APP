<?php
/**
 * Manage Products API — counterpart of website admin-product.php.
 *
 * Keep this separate from the distributor order catalog:
 * - manufacturer: manufacturer_inventory, scoped to own manufacturer_id.
 * - brand: manufacturer_inventory, scoped to linked manufacturer_id, read only.
 * - distributor: products, using the website admin-product.php visibility scope.
 *   ozie_visible_mfg_ids() returns null for distributors, so this table is not
 *   filtered by products.distributor_id in the website.
 *
 * Distributor ordering catalog is v1/distributor/catalog and always reads
 * manufacturer_inventory. Do not merge these data sources.
 */
if (!defined('OZIE_API')) fail('Direct access is not permitted.', 403);

$user = require_auth();
$userId = (int)($user['id'] ?? 0);
$role = strtolower(trim((string)($user['user_type'] ?? '')));
if ($userId <= 0) fail('Invalid authenticated user.', 401);
if (!in_array($role, ['manufacturer', 'brand', 'distributor'], true)) {
    fail('Manage Products is available to manufacturer, brand and distributor accounts only.', 403);
}
$db = db();
if (!$db instanceof mysqli) fail('Database connection is unavailable.', 503);
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
$requestBody = $method === 'POST' ? json_body() : [];

function ozie_manage_table_exists(mysqli $db, string $table): bool
{
    if (!preg_match('/^[A-Za-z0-9_]+$/', $table)) return false;
    $stmt = $db->prepare('SELECT 1 FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name = ? LIMIT 1');
    if (!$stmt) return false;
    $stmt->bind_param('s', $table);
    $stmt->execute();
    $found = $stmt->get_result()->num_rows > 0;
    $stmt->close();
    return $found;
}

function ozie_manage_columns(mysqli $db, string $table): array
{
    if (!preg_match('/^[A-Za-z0-9_]+$/', $table) || !ozie_manage_table_exists($db, $table)) return [];
    $columns = [];
    $result = $db->query("SHOW COLUMNS FROM `{$table}`");
    if ($result instanceof mysqli_result) {
        while ($row = $result->fetch_assoc()) $columns[] = (string)$row['Field'];
        $result->free();
    }
    return $columns;
}

function ozie_manage_bind(mysqli_stmt $stmt, array $values): void
{
    if (!$values) return;
    $types = '';
    foreach ($values as $value) {
        if (is_int($value)) $types .= 'i';
        elseif (is_float($value)) $types .= 'd';
        else $types .= 's';
    }
    $args = [$types];
    foreach ($values as &$value) $args[] = &$value;
    unset($value);
    if (!call_user_func_array([$stmt, 'bind_param'], $args)) throw new RuntimeException('Unable to bind manage-products query.');
}

function ozie_manage_manufacturer_id(mysqli $db, int $userId, array $user): array
{
    if (!ozie_manage_table_exists($db, 'ozie_manufacturers')) fail('Manufacturer mapping table is unavailable.', 503);
    $mCols = ozie_manage_columns($db, 'ozie_manufacturers');
    if (!in_array('id', $mCols, true)) fail('Manufacturer mapping schema is incomplete.', 503);
    $activeSql = in_array('status', $mCols, true) ? " AND LOWER(COALESCE(status, 'active')) = 'active'" : '';
    $select = ['id'];
    foreach (['manufacturer_name','manufacturer_code'] as $c) if (in_array($c, $mCols, true)) $select[] = $c;
    $selectSql = implode(', ', $select);
    $manufacturer = null;

    if (in_array('user_id', $mCols, true)) {
        $stmt = $db->prepare("SELECT {$selectSql} FROM ozie_manufacturers WHERE user_id = ?{$activeSql} LIMIT 1");
        $stmt->bind_param('i', $userId); $stmt->execute();
        $manufacturer = $stmt->get_result()->fetch_assoc(); $stmt->close();
    }
    if (!$manufacturer && in_array('manufacturer_code', $mCols, true)) {
        $uCols = ozie_manage_columns($db, 'users');
        if (in_array('manufacturer_code', $uCols, true)) {
            $u = $db->prepare('SELECT manufacturer_code FROM users WHERE id = ? LIMIT 1');
            $u->bind_param('i', $userId); $u->execute();
            $code = trim((string)($u->get_result()->fetch_assoc()['manufacturer_code'] ?? '')); $u->close();
            if ($code !== '') {
                $m = $db->prepare("SELECT {$selectSql} FROM ozie_manufacturers WHERE manufacturer_code = ?{$activeSql} LIMIT 1");
                $m->bind_param('s', $code); $m->execute();
                $manufacturer = $m->get_result()->fetch_assoc(); $m->close();
            }
        }
    }
    if (!$manufacturer) {
        $conditions = []; $params = [];
        if (in_array('email', $mCols, true) && trim((string)($user['email'] ?? '')) !== '') { $conditions[] = 'email = ?'; $params[] = trim((string)$user['email']); }
        if (in_array('mobile', $mCols, true) && trim((string)($user['mobile'] ?? '')) !== '') { $conditions[] = 'mobile = ?'; $params[] = trim((string)$user['mobile']); }
        if ($conditions) {
            $m = $db->prepare("SELECT {$selectSql} FROM ozie_manufacturers WHERE (" . implode(' OR ', $conditions) . "){$activeSql} LIMIT 1");
            ozie_manage_bind($m, $params); $m->execute();
            $manufacturer = $m->get_result()->fetch_assoc(); $m->close();
        }
    }
    if (!$manufacturer || (int)$manufacturer['id'] <= 0) fail('Your login is not linked to an active manufacturer. Contact administrator.', 403);
    return [(int)$manufacturer['id'], (string)($manufacturer['manufacturer_name'] ?? ''), (string)($manufacturer['manufacturer_code'] ?? '')];
}

function ozie_manage_upload_photo(int $userId): ?string
{
    $field = isset($_FILES['product_image']) ? 'product_image' : (isset($_FILES['photo']) ? 'photo' : '');
    if ($field === '' || (int)($_FILES[$field]['error'] ?? UPLOAD_ERR_NO_FILE) === UPLOAD_ERR_NO_FILE) return null;
    $file = $_FILES[$field];
    if ((int)($file['error'] ?? UPLOAD_ERR_OK) !== UPLOAD_ERR_OK) fail('Product image upload failed.', 422);
    if ((int)($file['size'] ?? 0) > 5 * 1024 * 1024) fail('Product image must be 5 MB or smaller.', 422);
    $tmp = (string)($file['tmp_name'] ?? '');
    if ($tmp === '' || !is_uploaded_file($tmp)) fail('Invalid product image upload.', 422);
    $finfo = finfo_open(FILEINFO_MIME_TYPE); $mime = $finfo ? finfo_file($finfo, $tmp) : '';
    if ($finfo) finfo_close($finfo);
    $types = ['image/jpeg'=>'jpg','image/png'=>'png','image/webp'=>'webp','image/gif'=>'gif'];
    if (!isset($types[$mime]) || @getimagesize($tmp) === false) fail('Only valid JPG, PNG, WEBP or GIF images are allowed.', 422);
    $root = rtrim((string)($_SERVER['DOCUMENT_ROOT'] ?? ''), DIRECTORY_SEPARATOR);
    if ($root === '') $root = dirname(__DIR__, 3);
    $dir = $root . DIRECTORY_SEPARATOR . 'uploads';
    if (!is_dir($dir) && !@mkdir($dir, 0755, true) && !is_dir($dir)) fail('Product image storage is unavailable.', 500);
    if (!is_writable($dir)) fail('Product image storage is not writable.', 500);
    $name = 'manage_product_' . $userId . '_' . bin2hex(random_bytes(10)) . '.' . $types[$mime];
    if (!move_uploaded_file($tmp, $dir . DIRECTORY_SEPARATOR . $name)) fail('Unable to save product image.', 500);
    return $name;
}

function ozie_manage_photo_url(?string $photo): ?string
{
    $photo = trim((string)$photo);
    if ($photo === '') return null;
    if (preg_match('#^https?://#i', $photo)) return $photo;
    $base = rtrim((string)config('public_base_url', ''), '/');
    if ($base === '') $base = 'https://' . (string)($_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com');
    return $base . '/uploads/' . rawurlencode(basename($photo));
}

function ozie_manage_category_valid(mysqli $db, int $categoryId, ?int $manufacturerId): bool
{
    if ($categoryId <= 0 || !ozie_manage_table_exists($db, 'category')) return false;
    $cols = ozie_manage_columns($db, 'category');
    if ($manufacturerId !== null && in_array('manufacturer_id', $cols, true)) {
        $stmt = $db->prepare('SELECT id FROM category WHERE id = ? AND manufacturer_id IN (0, ?) LIMIT 1');
        $stmt->bind_param('ii', $categoryId, $manufacturerId);
    } else {
        $stmt = $db->prepare('SELECT id FROM category WHERE id = ? LIMIT 1');
        $stmt->bind_param('i', $categoryId);
    }
    $stmt->execute(); $ok = (bool)$stmt->get_result()->fetch_assoc(); $stmt->close();
    return $ok;
}

// Resolve the inventory view exactly as admin-product.php + ozie-scope.php do.
// Distributor users have a null manufacturer visibility scope on the website,
// so their products table query is intentionally not filtered by distributor_id.
$manufacturerId = null; $manufacturerName = ''; $manufacturerCode = '';
$dist = null; $distId = 0;
if (in_array($role, ['manufacturer','brand'], true)) {
    [$manufacturerId, $manufacturerName, $manufacturerCode] = ozie_manage_manufacturer_id($db, $userId, $user);
    $inventoryType = strtolower(trim((string)($_GET['inventory'] ?? $_GET['inventory_type'] ?? $requestBody['inventory'] ?? $requestBody['inventory_type'] ?? 'manufacturer')));
    if (!in_array($inventoryType, ['manufacturer','distributor'], true)) $inventoryType = 'manufacturer';
    $table = $inventoryType === 'manufacturer' ? 'manufacturer_inventory' : 'products';
    $ownerColumn = 'manufacturer_id';
    $ownerId = $manufacturerId;
    $canMutate = $role === 'manufacturer';
    $canCreate = $role === 'manufacturer' && $inventoryType === 'manufacturer';
} else {
    $inventoryType = 'distributor';
    $table = 'products';
    // Match admin-product.php + ozie-scope.php exactly: distributor users have
    // an unrestricted products-table visibility scope (visible_mfg_ids = null).
    // Do NOT filter by products.distributor_id; the website does not do so.
    $ownerColumn = null;
    $canMutate = true;
    $canCreate = false; // Website only creates new manufacturer_inventory rows from this page.
    $d = $db->prepare('SELECT * FROM distributor WHERE user_id = ? LIMIT 1');
    $d->bind_param('i', $userId); $d->execute(); $dist = $d->get_result()->fetch_assoc(); $d->close();
    if (!$dist) fail('Distributor profile was not found for this account.', 404);
    if (strtolower((string)($dist['status'] ?? 'active')) !== 'active') fail('This distributor account is inactive.', 403);
    $distId = (int)($dist['id'] ?? 0);
    if ($distId <= 0) fail('Distributor inventory scope is unavailable.', 503);
    $ownerId = $distId;
}

$productCols = ozie_manage_columns($db, $table);
if (!$productCols) fail('The selected product inventory table is unavailable.', 503);
if ($ownerColumn !== null && !in_array($ownerColumn, $productCols, true)) {
    fail($table . ' is missing the ' . $ownerColumn . ' ownership column. The API will not expose unscoped inventory.', 503);
}
if ($method === 'GET') {
    $page = max(1, (int)($_GET['page'] ?? 1));
    $limit = max(1, min(100, (int)($_GET['limit'] ?? 20)));
    $offset = ($page - 1) * $limit;
    $search = trim((string)($_GET['search'] ?? $_GET['q'] ?? ''));
    $categoryId = max(0, (int)($_GET['category_id'] ?? $_GET['cat'] ?? 0));
    $brand = trim((string)($_GET['brand'] ?? ''));
    $status = trim((string)($_GET['availability_status'] ?? ''));
    // Manufacturer/brand inventory is owner-scoped. Distributor products mirror
    // the website's unrestricted products table visibility.
    $where = ['1=1'];
    $params = []; $types = '';
    if ($ownerColumn !== null) { $where[] = "`{$ownerColumn}` = ?"; $params[] = $ownerId; $types .= 'i'; }
    if ($categoryId > 0 && in_array('category_id', $productCols, true)) { $where[] = 'category_id = ?'; $params[] = $categoryId; $types .= 'i'; }
    if ($brand !== '' && in_array('brand', $productCols, true)) { $where[] = 'brand = ?'; $params[] = $brand; $types .= 's'; }
    if ($status !== '' && in_array('availability_status', $productCols, true)) { $where[] = "LOWER(COALESCE(availability_status, 'available')) = ?"; $params[] = strtolower($status); $types .= 's'; }
    if ($search !== '') {
        $searchCols = array_values(array_intersect(['name','brand','manufacturer_code','category'], $productCols));
        if ($searchCols) {
            $bits = []; $like = '%' . $search . '%';
            foreach ($searchCols as $col) { $bits[] = "`{$col}` LIKE ?"; $params[] = $like; $types .= 's'; }
            $bits[] = 'CAST(id AS CHAR) LIKE ?'; $params[] = $like; $types .= 's';
            $where[] = '(' . implode(' OR ', $bits) . ')';
        }
    }
    $whereSql = ' WHERE ' . implode(' AND ', $where);
    $count = $db->prepare("SELECT COUNT(*) AS total FROM `{$table}`{$whereSql}");
    ozie_manage_bind($count, $params); $count->execute();
    $total = (int)($count->get_result()->fetch_assoc()['total'] ?? 0); $count->close();

    $selectFields = array_values(array_intersect(['id','meta_retailer_id','manufacturer_code','category_id','category','name','brand','master_product_id','manufacturer_id','availability_status','stock','price','mrp_case','mrp_bottle','billing_case','details','photo','units','packing_type','unit_size','distributor_id'], $productCols));
    $selectSql = implode(', ', array_map(static function($field) { return '`' . $field . '`'; }, $selectFields));
    $listParams = array_merge($params, [$offset, $limit]);
    $orderSql = in_array('availability_status', $productCols, true)
        ? "ORDER BY CASE availability_status WHEN 'Available' THEN 1 WHEN 'Upcoming' THEN 2 WHEN 'Unavailable' THEN 3 ELSE 4 END, id DESC"
        : 'ORDER BY id DESC';
    $stmt = $db->prepare("SELECT {$selectSql} FROM `{$table}`{$whereSql} {$orderSql} LIMIT ?, ?");
    ozie_manage_bind($stmt, $listParams); $stmt->execute();
    $rows = $stmt->get_result()->fetch_all(MYSQLI_ASSOC) ?: []; $stmt->close();

    $categories = [];
    if (ozie_manage_table_exists($db, 'category')) {
        $catCols = ozie_manage_columns($db, 'category');
        if ($inventoryType === 'manufacturer' && in_array('manufacturer_id', $catCols, true)) {
            $cat = $db->prepare('SELECT id, name FROM category WHERE manufacturer_id IN (0, ?) ORDER BY name');
            $cat->bind_param('i', $ownerId);
        } elseif ($inventoryType === 'distributor') {
            // Same as admin-product.php: categories used by any products row.
            $cat = $db->prepare('SELECT DISTINCT c.id, c.name FROM category c INNER JOIN products p ON p.category_id = c.id ORDER BY c.name');
        } else {
            $cat = $db->prepare('SELECT id, name FROM category ORDER BY name');
        }
        $cat->execute(); $categories = $cat->get_result()->fetch_all(MYSQLI_ASSOC) ?: []; $cat->close();
    }
    $brands = [];
    if (in_array('brand', $productCols, true)) {
        $brandWhere = $ownerColumn !== null ? " WHERE `{$ownerColumn}` = ? AND" : ' WHERE';
        $b = $db->prepare("SELECT DISTINCT brand FROM `{$table}`{$brandWhere} brand IS NOT NULL AND TRIM(brand) <> '' ORDER BY brand");
        if ($ownerColumn !== null) $b->bind_param('i', $ownerId);
        $b->execute();
        foreach ($b->get_result()->fetch_all(MYSQLI_ASSOC) as $row) $brands[] = (string)$row['brand'];
        $b->close();
    }
    $categoryLookup = [];
    if (ozie_manage_table_exists($db, 'category')) {
        $cr = $db->query('SELECT id, name FROM category');
        if ($cr instanceof mysqli_result) {
            while ($crow = $cr->fetch_assoc()) $categoryLookup[(int)$crow['id']] = (string)$crow['name'];
            $cr->free();
        }
    }
    $manufacturerLookup = [];
    if (ozie_manage_table_exists($db, 'ozie_manufacturers')) {
        $mCols = ozie_manage_columns($db, 'ozie_manufacturers');
        if (in_array('manufacturer_code', $mCols, true) && in_array('manufacturer_name', $mCols, true)) {
            $mr = $db->query('SELECT manufacturer_code, manufacturer_name FROM ozie_manufacturers');
            if ($mr instanceof mysqli_result) {
                while ($mrow = $mr->fetch_assoc()) $manufacturerLookup[strtoupper(trim((string)$mrow['manufacturer_code']))] = (string)$mrow['manufacturer_name'];
                $mr->free();
            }
        }
    }
    $products = [];
    foreach ($rows as $p) {
        $products[] = [
            'id' => (int)$p['id'], 'product_id' => (int)$p['id'],
            'sku' => 'PROD-' . str_pad((string)$p['id'], 4, '0', STR_PAD_LEFT),
            'meta_retailer_id' => $p['meta_retailer_id'] ?? null,
            'master_product_id' => isset($p['master_product_id']) ? (int)$p['master_product_id'] : null,
            'inventory_type' => $inventoryType,
            'manufacturer_id' => isset($p['manufacturer_id']) ? (int)$p['manufacturer_id'] : null,
            'manufacturer_code' => $p['manufacturer_code'] ?? null,
            'manufacturer_name' => $manufacturerLookup[strtoupper(trim((string)($p['manufacturer_code'] ?? '')))] ?? null,
            'distributor_id' => $inventoryType === 'distributor' ? (isset($p['distributor_id']) ? (int)$p['distributor_id'] : null) : null,
            'category_id' => (int)($p['category_id'] ?? 0),
            'category_name' => trim((string)($p['category'] ?? '')) !== '' ? (string)$p['category'] : (string)($categoryLookup[(int)($p['category_id'] ?? 0)] ?? ''),
            'name' => (string)($p['name'] ?? ''), 'brand' => (string)($p['brand'] ?? ''),
            'availability_status' => (string)($p['availability_status'] ?? 'Available'),
            'stock' => (int)($p['stock'] ?? 0), 'price' => (float)($p['price'] ?? 0),
            'mrp_case' => (float)($p['mrp_case'] ?? 0), 'mrp_bottle' => (float)($p['mrp_bottle'] ?? 0),
            'billing_case' => (float)($p['billing_case'] ?? 0), 'details' => (string)($p['details'] ?? ''),
            'photo' => $p['photo'] ?? null, 'photo_url' => ozie_manage_photo_url($p['photo'] ?? null),
            'units' => (int)($p['units'] ?? 0), 'packing_type' => $p['packing_type'] ?? null,
            'unit_size' => $p['unit_size'] ?? null,
        ];
    }
    ok([
        'inventory_type' => $inventoryType,
        'owner' => $role === 'distributor'
            ? ['type'=>'distributor','id'=>$ownerId,'name'=>trim((string)($dist['name'] ?? $user['name'] ?? ''))]
            : ['type'=>'manufacturer','id'=>$ownerId,'name'=>$manufacturerName,'code'=>$manufacturerCode],
        'products' => $products,
        'categories' => array_map(static function($c) { return ['id'=>(int)$c['id'],'name'=>(string)$c['name']]; }, $categories),
        'brands' => $brands,
        'pagination' => ['page'=>$page,'limit'=>$limit,'total'=>$total,'total_pages'=>(int)ceil($total / $limit)],
        'permissions' => [
            'can_create' => $canCreate,
            'can_update' => $canMutate && ($role !== 'brand'),
            'can_delete' => $canMutate && ($role !== 'brand'),
            'can_toggle_status' => $canMutate && ($role !== 'brand'),
            'can_add_category' => in_array($role, ['manufacturer','distributor'], true),
        ],
    ], 'Manage Products loaded successfully.');
}

if ($method !== 'POST') fail('Method not allowed.', 405);
if ($role === 'brand') fail('Brand accounts have read-only product access.', 403);
$body = array_merge($_POST, $requestBody);
$action = strtolower(trim((string)($body['action'] ?? '')));
if (!in_array($action, ['create','update','delete','toggle_status','add_category'], true)) {
    fail('Unsupported action. Use create, update, delete, toggle_status or add_category.', 422);
}

if ($action === 'add_category') {
    $categoryName = trim((string)($body['name'] ?? $body['category_name'] ?? ''));
    if ($categoryName === '' || strlen($categoryName) > 255) fail('A category name up to 255 characters is required.', 422);
    if (!ozie_manage_table_exists($db, 'category')) fail('Category table is unavailable.', 503);
    $catCols = ozie_manage_columns($db, 'category');
    $scopeSql = ($role === 'manufacturer' && in_array('manufacturer_id', $catCols, true)) ? ' AND manufacturer_id IN (0, ?)' : '';
    if ($scopeSql !== '') {
        $catOwnerForDuplicate = (int)$ownerId;
        $dup = $db->prepare('SELECT id FROM category WHERE LOWER(name) = LOWER(?)' . $scopeSql . ' LIMIT 1');
        $dup->bind_param('si', $categoryName, $catOwnerForDuplicate);
    } else {
        $dup = $db->prepare('SELECT id FROM category WHERE LOWER(name) = LOWER(?) LIMIT 1');
        $dup->bind_param('s', $categoryName);
    }
    $dup->execute(); $existing = $dup->get_result()->fetch_assoc(); $dup->close();
    if ($existing) fail('Category already exists.', 409, ['category_id'=>(int)$existing['id']]);
    $alias = strtolower(trim(preg_replace('/[^a-z0-9]+/i', '-', $categoryName), '-'));
    $insertColumns = ['name'];
    $insertValues = [$categoryName];
    if (in_array('alias', $catCols, true)) { $insertColumns[] = 'alias'; $insertValues[] = $alias; }
    if (in_array('photo', $catCols, true)) { $insertColumns[] = 'photo'; $insertValues[] = ''; }
    if (in_array('manufacturer_id', $catCols, true)) {
        $insertColumns[] = 'manufacturer_id';
        $insertValues[] = $role === 'manufacturer' ? (int)$ownerId : 0;
    }
    $quotedColumns = implode(', ', array_map(static function($column) { return '`' . $column . '`'; }, $insertColumns));
    $placeholders = implode(', ', array_fill(0, count($insertValues), '?'));
    $ins = $db->prepare("INSERT INTO category ({$quotedColumns}) VALUES ({$placeholders})");
    ozie_manage_bind($ins, $insertValues);
    $ins->execute(); $categoryId = (int)$db->insert_id; $ins->close();
    ok(['category_id'=>$categoryId,'name'=>$categoryName], 'Category added successfully.', 201);
}

if ($action === 'create') {
    if ($role !== 'manufacturer' || $inventoryType !== 'manufacturer') fail('New products can only be created in your manufacturer inventory.', 403);
    if (!in_array('manufacturer_id', $productCols, true)) fail('manufacturer_inventory is missing manufacturer_id. Run the website Manage Products schema setup once, then retry.', 503);
    $name = trim((string)($body['name'] ?? ''));
    $categoryId = (int)($body['category_id'] ?? 0);
    if ($name === '' || strlen($name) > 255) fail('Product name up to 255 characters is required.', 422);
    if (!ozie_manage_category_valid($db, $categoryId, (int)$ownerId)) fail('Select a valid category for your manufacturer.', 422);
    $stock = max(0, (int)($body['stock'] ?? 0));
    $price = $body['price'] ?? '0';
    if (!is_numeric($price) || (float)$price < 0) fail('Price must be a valid non-negative number.', 422);
    $billing = (float)($body['billing_case'] ?? $price);
    $mrpCase = (float)($body['mrp_case'] ?? 0); $mrpBottle = (float)($body['mrp_bottle'] ?? 0);
    if ($billing < 0 || $mrpCase < 0 || $mrpBottle < 0) fail('Prices cannot be negative.', 422);
    $brand = trim((string)($body['brand'] ?? $manufacturerName));
    $status = trim((string)($body['availability_status'] ?? 'Available'));
    if (!in_array($status, ['Available','Upcoming','Unavailable','Hidden'], true)) fail('Invalid availability_status.', 422);
    $details = trim((string)($body['details'] ?? '')); $units = max(0, (int)($body['units'] ?? 0));
    $packing = trim((string)($body['packing_type'] ?? 'PET Bottles per Case')); $unitSize = trim((string)($body['unit_size'] ?? ''));
    $photo = ozie_manage_upload_photo($userId) ?? '';
    $ins = $db->prepare('INSERT INTO manufacturer_inventory (manufacturer_id, category_id, name, brand, availability_status, stock, price, mrp_case, mrp_bottle, billing_case, details, photo, units, packing_type, unit_size) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)');
    $priceString = (string)$price;
    ozie_manage_bind($ins, [(int)$ownerId, $categoryId, $name, $brand, $status, $stock, $priceString, $mrpCase, $mrpBottle, $billing, $details, $photo, $units, $packing, $unitSize]);
    $ins->execute(); $id = (int)$db->insert_id; $ins->close();
    ok(['product_id'=>$id,'inventory_type'=>$inventoryType,'manufacturer_id'=>(int)$ownerId,'name'=>$name,'availability_status'=>$status], 'Product created successfully.', 201);
}

$productId = (int)($body['product_id'] ?? $body['id'] ?? 0);
if ($productId <= 0) fail('A valid product_id is required.', 422);
$ownSql = "SELECT id, photo FROM `{$table}` WHERE id = ?" . ($ownerColumn !== null ? " AND `{$ownerColumn}` = ?" : '') . ' LIMIT 1';
$own = $db->prepare($ownSql);
if ($ownerColumn !== null) $own->bind_param('ii', $productId, $ownerId); else $own->bind_param('i', $productId);
$own->execute();
$ownedProduct = $own->get_result()->fetch_assoc(); $own->close();
if (!$ownedProduct) fail('Product not found in your own inventory.', 404);

if ($action === 'delete') {
    $delSql = "DELETE FROM `{$table}` WHERE id = ?" . ($ownerColumn !== null ? " AND `{$ownerColumn}` = ?" : '');
    $del = $db->prepare($delSql);
    if ($ownerColumn !== null) $del->bind_param('ii', $productId, $ownerId); else $del->bind_param('i', $productId);
    $del->execute(); $deleted = $del->affected_rows; $del->close();
    if ($deleted !== 1) fail('Product could not be deleted.', 409);
    ok(['product_id'=>$productId,'inventory_type'=>$inventoryType,'deleted'=>true], 'Product deleted successfully.');
}

if ($action === 'toggle_status') {
    if (!in_array('availability_status', $productCols, true)) fail('Availability status is not supported by this inventory table.', 503);
    $newStatus = strtolower(trim((string)($body['availability_status'] ?? '')));
    if ($newStatus === '') $newStatus = 'hidden';
    $newStatus = $newStatus === 'hidden' ? 'Hidden' : ($newStatus === 'available' ? 'Available' : '');
    if ($newStatus === '') fail('Use availability_status Hidden or Available.', 422);
    $toggleSql = "UPDATE `{$table}` SET availability_status = ? WHERE id = ?" . ($ownerColumn !== null ? " AND `{$ownerColumn}` = ?" : '');
    $up = $db->prepare($toggleSql);
    if ($ownerColumn !== null) $up->bind_param('sii', $newStatus, $productId, $ownerId); else $up->bind_param('si', $newStatus, $productId);
    $up->execute(); $up->close();
    ok(['product_id'=>$productId,'inventory_type'=>$inventoryType,'availability_status'=>$newStatus], 'Product visibility updated.');
}

$allowed = ['category_id','name','brand','availability_status','stock','price','mrp_case','mrp_bottle','billing_case','details','units','packing_type','unit_size'];
$changes = [];
foreach ($allowed as $field) if (array_key_exists($field, $body) && in_array($field, $productCols, true)) $changes[$field] = $body[$field];
$uploadedPhoto = ozie_manage_upload_photo($userId);
if ($uploadedPhoto !== null && in_array('photo', $productCols, true)) $changes['photo'] = $uploadedPhoto;
if (!$changes) fail('No supported product fields were supplied.', 422);
if (isset($changes['category_id'])) {
    $categoryOwner = $role === 'manufacturer' ? (int)$ownerId : null;
    if (!ozie_manage_category_valid($db, (int)$changes['category_id'], $categoryOwner)) fail('Invalid category.', 422);
    if ($inventoryType === 'distributor' && in_array('category', $productCols, true)) {
        $cat = $db->prepare('SELECT name FROM category WHERE id = ? LIMIT 1');
        $catId = (int)$changes['category_id']; $cat->bind_param('i', $catId); $cat->execute();
        $changes['category'] = (string)($cat->get_result()->fetch_assoc()['name'] ?? ''); $cat->close();
    }
}
if (isset($changes['name'])) { $changes['name'] = trim((string)$changes['name']); if ($changes['name'] === '' || strlen($changes['name']) > 255) fail('Product name is invalid.', 422); }
if (isset($changes['availability_status']) && !in_array((string)$changes['availability_status'], ['Available','Upcoming','Unavailable','Hidden'], true)) fail('Invalid availability_status.', 422);
if (isset($changes['stock'])) { $changes['stock'] = (int)$changes['stock']; if ($changes['stock'] < 0) fail('Stock cannot be negative.', 422); }
foreach (['price','mrp_case','mrp_bottle','billing_case'] as $field) {
    if (isset($changes[$field])) {
        if (!is_numeric($changes[$field]) || (float)$changes[$field] < 0) fail('Invalid ' . $field . '.', 422);
        $changes[$field] = $field === 'price' ? (string)$changes[$field] : (float)$changes[$field];
    }
}
if (isset($changes['units'])) $changes['units'] = max(0, (int)$changes['units']);
foreach (['brand','details','packing_type','unit_size','category'] as $field) if (isset($changes[$field])) $changes[$field] = trim((string)$changes[$field]);
$set = []; $values = [];
foreach ($changes as $field => $value) {
    if (!in_array($field, $productCols, true)) continue;
    $set[] = '`' . $field . '` = ?'; $values[] = $value;
}
if (!$set) fail('No supported product fields are available in this database.', 422);
$values[] = $productId;
$updateScopeSql = $ownerColumn !== null ? " AND `{$ownerColumn}` = ?" : '';
if ($ownerColumn !== null) $values[] = $ownerId;
$up = $db->prepare("UPDATE `{$table}` SET " . implode(', ', $set) . " WHERE id = ?{$updateScopeSql}");
ozie_manage_bind($up, $values); $up->execute(); $changed = $up->affected_rows > 0; $up->close();
$reloadSql = "SELECT * FROM `{$table}` WHERE id = ?{$updateScopeSql} LIMIT 1";
$reload = $db->prepare($reloadSql);
if ($ownerColumn !== null) $reload->bind_param('ii', $productId, $ownerId); else $reload->bind_param('i', $productId);
$reload->execute(); $updated = $reload->get_result()->fetch_assoc(); $reload->close();
if (!$updated) fail('Updated product could not be reloaded.', 500);
$updated['id'] = (int)$updated['id'];
if (isset($updated['stock'])) $updated['stock'] = (int)$updated['stock'];
if (isset($updated['photo'])) $updated['photo_url'] = ozie_manage_photo_url((string)$updated['photo']);
ok(['product'=>$updated,'inventory_type'=>$inventoryType,'changed'=>$changed], 'Product updated successfully.');
