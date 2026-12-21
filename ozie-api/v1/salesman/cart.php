<?php
/**
 * Ozie API — Salesman Cart
 *
 * Endpoints:
 *   GET  /v1/salesman/cart(?retailer_id=...)
 *   POST /v1/salesman/cart
 *     Actions: add (default), update/set, plus, minus, remove/delete, clear/discard, set_retailer, get
 *
 * Auth: Bearer Token (Salesman)
 */

if (!defined('OZIE_API')) {
    fail('Direct access is not permitted.', 403);
}

require_once dirname(__DIR__, 2) . '/core/distributor_mobile_helpers.php';

$db = db();
if (!$db instanceof mysqli) {
    fail('Database connection unavailable.', 500);
}

// ── 1. Authentication & Salesman Context ───────────────────
$user = require_auth();
if (is_object($user)) {
    $user = (array)$user;
}

$userId = (int)($user['id'] ?? $user['user_id'] ?? 0);
$userType = strtolower(trim((string)($user['user_type'] ?? $user['role'] ?? '')));
if ($userId <= 0) {
    fail('Authentication required.', 401);
}

$smCols = dist_mobile_table_columns($db, 'salesman');
if (!isset($smCols['id'], $smCols['user_id'])) {
    fail('Salesman profile table is not available.', 503);
}

$smSelect = ['id', 'user_id'];
foreach (['name', 'distributor_id', 'status'] as $col) {
    if (isset($smCols[$col])) {
        $smSelect[] = $col;
    }
}

$smStmt = $db->prepare('SELECT ' . implode(', ', $smSelect) . ' FROM salesman WHERE user_id = ? LIMIT 1');
$smStmt->bind_param('i', $userId);
$smStmt->execute();
$salesmanRow = $smStmt->get_result()->fetch_assoc();
$smStmt->close();

if (!$salesmanRow && $userType !== 'salesman') {
    fail('Only salesman accounts can access Salesman Cart API.', 403);
}
if (!$salesmanRow) {
    fail('Salesman profile was not found for this account.', 404);
}
if (isset($salesmanRow['status']) && trim((string)$salesmanRow['status']) !== '' && strtolower(trim((string)$salesmanRow['status'])) !== 'active') {
    fail('Salesman account is inactive.', 403);
}

$salesmanId = (int)$salesmanRow['id'];
$salesmanName = trim((string)($salesmanRow['name'] ?? $user['name'] ?? 'Salesman'));
$sessionId = 'api-salesman-' . $userId;

// ── 2. Ensure Cart Table Exists (Before Any Transaction) ───
$db->query(
    "CREATE TABLE IF NOT EXISTS `salesman_cart` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `session_id` VARCHAR(120) NOT NULL DEFAULT '',
        `user_id` INT UNSIGNED NOT NULL,
        `salesman_id` INT UNSIGNED NOT NULL,
        `retailer_id` INT UNSIGNED NOT NULL DEFAULT 0,
        `product_id` INT UNSIGNED NOT NULL,
        `product_name` VARCHAR(255) NOT NULL DEFAULT '',
        `price` DECIMAL(12,2) NOT NULL DEFAULT 0.00,
        `billing_case` DECIMAL(12,2) NOT NULL DEFAULT 0.00,
        `product_quantity` INT UNSIGNED NOT NULL DEFAULT 1,
        `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uq_salesman_retailer_product` (`user_id`, `retailer_id`, `product_id`),
        KEY `idx_user_id` (`user_id`),
        KEY `idx_salesman_id` (`salesman_id`),
        KEY `idx_retailer_id` (`retailer_id`),
        KEY `idx_product_id` (`product_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4"
);

// ── 3. Schema-Aware Helpers ────────────────────────────────
$productCols = dist_mobile_table_columns($db, 'products');
$hasMasterProductId = isset($productCols['master_product_id']);
$hasStock = isset($productCols['stock']);
$hasBillingCase = isset($productCols['billing_case']);
$hasMrpCase = isset($productCols['mrp_case']);
$hasMrpBottle = isset($productCols['mrp_bottle']);
$hasUnits = isset($productCols['units']);
$hasBrand = isset($productCols['brand']);
$hasCategoryId = isset($productCols['category_id']);
$hasPhoto = isset($productCols['photo']);
$hasPackingType = isset($productCols['packing_type']);
$hasUnitSize = isset($productCols['unit_size']);
$hasAvailabilityStatus = isset($productCols['availability_status']);

$resolvePhotoUrl = static function (?string $photo): ?string {
    $p = trim((string)$photo);
    if ($p === '') {
        return null;
    }
    if (preg_match('#^https?://#i', $p)) {
        return $p;
    }
    $base = rtrim((string)config('public_base_url', ''), '/');
    if ($base === '') {
        $https = (!empty($_SERVER['HTTPS']) && strtolower((string)$_SERVER['HTTPS']) !== 'off')
            || (($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https');
        $host = preg_replace('/[^a-zA-Z0-9.:-]/', '', (string)($_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com'));
        $base = ($https ? 'https://' : 'http://') . $host;
    }
    $clean = ltrim(str_replace('\\', '/', $p), '/');
    if (strpos($clean, 'uploads/') === 0) {
        return $base . '/' . $clean;
    }
    return $base . '/uploads/' . $clean;
};

$validateRetailer = static function (int $retailerId) use ($db): ?array {
    if ($retailerId <= 0) {
        return null;
    }
    if (dist_mobile_table_exists($db, 'vendor_data_sheet')) {
        $st = $db->prepare('SELECT id, shop_name FROM vendor_data_sheet WHERE id = ? LIMIT 1');
        $st->bind_param('i', $retailerId);
        $st->execute();
        $row = $st->get_result()->fetch_assoc();
        $st->close();
        if ($row) {
            return ['retailer_id' => $retailerId, 'shop_name' => (string)($row['shop_name'] ?? '')];
        }
    }
    if (dist_mobile_table_exists($db, 'retailer')) {
        $rCols = dist_mobile_table_columns($db, 'retailer');
        $nameExpr = isset($rCols['shop_name'])
            ? "COALESCE(NULLIF(TRIM(shop_name), ''), name)"
            : 'name';
        $st = $db->prepare("SELECT id, user_id, {$nameExpr} AS shop_name FROM retailer WHERE user_id = ? OR id = ? LIMIT 1");
        $st->bind_param('ii', $retailerId, $retailerId);
        $st->execute();
        $row = $st->get_result()->fetch_assoc();
        $st->close();
        if ($row) {
            return ['retailer_id' => $retailerId, 'shop_name' => (string)($row['shop_name'] ?? '')];
        }
    }
    throw new DomainException('Selected retailer was not found.', 404);
};

$loadProductForUpdate = static function (int $productId) use (
    $db,
    $hasMasterProductId,
    $hasStock,
    $hasBillingCase,
    $hasAvailabilityStatus
): array {
    $stockExpr = $hasStock
        ? ($hasMasterProductId ? 'CASE WHEN p.master_product_id > 0 THEN COALESCE(m.stock, p.stock) ELSE p.stock END' : 'p.stock')
        : '0';
    $billingExpr = $hasBillingCase ? 'p.billing_case' : 'p.price';
    $availExpr = $hasAvailabilityStatus ? 'p.availability_status' : "'Available'";
    $masterJoin = $hasMasterProductId ? 'LEFT JOIN products m ON p.master_product_id = m.id' : '';

    $sql = "SELECT p.id, p.name, p.price, {$billingExpr} AS billing_case,
                   {$stockExpr} AS stock, {$availExpr} AS availability_status
              FROM products p
              {$masterJoin}
             WHERE p.id = ?
             LIMIT 1
               FOR UPDATE";
    $stmt = $db->prepare($sql);
    $stmt->bind_param('i', $productId);
    $stmt->execute();
    $product = $stmt->get_result()->fetch_assoc();
    $stmt->close();

    if (!$product) {
        throw new DomainException('Product was not found.', 404);
    }

    $availStatus = trim((string)($product['availability_status'] ?? 'Available'));
    $stock = (int)($product['stock'] ?? 0);
    if ($availStatus !== '' && strtolower($availStatus) !== 'available') {
        throw new DomainException("Cannot purchase. Product is {$availStatus}.", 409);
    }
    if ($hasStock && $stock <= 0) {
        throw new DomainException('Product is out of stock.', 409);
    }

    $billing = (float)($product['billing_case'] ?? 0);
    if ($billing <= 0) {
        $billing = (float)($product['price'] ?? 0);
    }
    if ($billing <= 0) {
        throw new DomainException('Product price is not configured.', 409);
    }

    $product['_effective_price'] = round($billing, 2);
    $product['_effective_stock'] = $stock;
    return $product;
};

$getCart = static function (?int $retailerFilter = null) use (
    $db,
    $userId,
    $salesmanId,
    $salesmanName,
    $hasMasterProductId,
    $hasStock,
    $hasBillingCase,
    $hasMrpCase,
    $hasMrpBottle,
    $hasUnits,
    $hasBrand,
    $hasCategoryId,
    $hasPhoto,
    $hasPackingType,
    $hasUnitSize,
    $hasAvailabilityStatus,
    $resolvePhotoUrl
): array {
    $stockExpr = $hasStock
        ? ($hasMasterProductId ? 'CASE WHEN p.master_product_id > 0 THEN COALESCE(m.stock, p.stock) ELSE p.stock END' : 'p.stock')
        : '0';
    $masterJoin = $hasMasterProductId ? 'LEFT JOIN products m ON p.master_product_id = m.id' : '';

    $selectCols = [
        'c.id AS cart_id',
        'c.retailer_id',
        'c.product_id',
        'c.product_name AS cart_product_name',
        'c.price AS cart_price',
        'c.billing_case AS cart_billing_case',
        'c.product_quantity',
        'p.name AS catalog_name',
        'p.price AS catalog_price',
        ($hasBillingCase ? 'p.billing_case' : 'p.price') . ' AS catalog_billing_case',
        ($hasMrpCase ? 'p.mrp_case' : '0') . ' AS mrp_case',
        ($hasMrpBottle ? 'p.mrp_bottle' : '0') . ' AS mrp_bottle',
        ($hasUnits ? 'p.units' : '1') . ' AS units',
        ($hasBrand ? 'p.brand' : "''") . ' AS brand',
        ($hasCategoryId ? 'p.category_id' : '0') . ' AS category_id',
        ($hasPhoto ? 'p.photo' : 'NULL') . ' AS photo',
        ($hasPackingType ? 'p.packing_type' : 'NULL') . ' AS packing_type',
        ($hasUnitSize ? 'p.unit_size' : 'NULL') . ' AS unit_size',
        ($hasAvailabilityStatus ? 'p.availability_status' : "'Available'") . ' AS availability_status',
        "{$stockExpr} AS stock",
    ];

    $where = 'c.user_id = ?';
    $types = 'i';
    $params = [$userId];
    if ($retailerFilter !== null && $retailerFilter > 0) {
        $where .= ' AND c.retailer_id = ?';
        $types .= 'i';
        $params[] = $retailerFilter;
    }

    $sql = 'SELECT ' . implode(', ', $selectCols) . "
              FROM salesman_cart c
              LEFT JOIN products p ON p.id = c.product_id
              {$masterJoin}
             WHERE {$where}
             ORDER BY c.id DESC";

    $stmt = $db->prepare($sql);
    dist_mobile_bind($stmt, $types, $params);
    $stmt->execute();
    $rows = $stmt->get_result()->fetch_all(MYSQLI_ASSOC) ?: [];
    $stmt->close();

    $items = [];
    $totalCases = 0;
    $subtotal = 0.0;
    $totalMrp = 0.0;
    $hasStockIssue = false;
    $detectedRetailerId = $retailerFilter ?? 0;

    foreach ($rows as $row) {
        $qty = max(0, (int)($row['product_quantity'] ?? 0));
        $rowRetailerId = (int)($row['retailer_id'] ?? 0);
        if ($detectedRetailerId === 0 && $rowRetailerId > 0) {
            $detectedRetailerId = $rowRetailerId;
        }

        $unitPrice = (float)($row['catalog_billing_case'] ?? 0);
        if ($unitPrice <= 0) {
            $unitPrice = (float)($row['catalog_price'] ?? 0);
        }
        if ($unitPrice <= 0) {
            $unitPrice = (float)($row['cart_billing_case'] ?? 0);
        }
        if ($unitPrice <= 0) {
            $unitPrice = (float)($row['cart_price'] ?? 0);
        }
        $unitPrice = round($unitPrice, 2);

        $units = max(1, (int)($row['units'] ?? 1));
        $mrpCase = (float)($row['mrp_case'] ?? 0);
        if ($mrpCase <= 0) {
            $mrpBottle = (float)($row['mrp_bottle'] ?? 0);
            $mrpCase = $mrpBottle > 0 ? ($mrpBottle * $units) : $unitPrice;
        }
        if ($mrpCase < $unitPrice) {
            $mrpCase = $unitPrice;
        }
        $mrpCase = round($mrpCase, 2);

        $stock = (int)($row['stock'] ?? 0);
        $availStatus = trim((string)($row['availability_status'] ?? 'Unavailable'));
        $productExists = !empty($row['catalog_name']);
        $isAvailable = $productExists
            && ($availStatus === '' || strtolower($availStatus) === 'available')
            && (!$hasStock || $stock > 0);
        $stockValid = $isAvailable && (!$hasStock || $qty <= $stock);
        if (!$stockValid) {
            $hasStockIssue = true;
        }

        $lineTotal = round($unitPrice * $qty, 2);
        $lineMrp = round($mrpCase * $qty, 2);
        $totalCases += $qty;
        $subtotal += $lineTotal;
        $totalMrp += $lineMrp;

        $productName = trim((string)($row['catalog_name'] ?: $row['cart_product_name']));
        $items[] = [
            'cart_id' => (int)$row['cart_id'],
            'cart_item_id' => (int)$row['cart_id'],
            'retailer_id' => $rowRetailerId,
            'product_id' => (int)$row['product_id'],
            'product_name' => $productName,
            'brand' => (string)($row['brand'] ?? ''),
            'category_id' => (int)($row['category_id'] ?? 0),
            'photo_url' => $resolvePhotoUrl($row['photo'] ?? null),
            'units_per_case' => $units,
            'packing_type' => $row['packing_type'] ?? null,
            'unit_size' => $row['unit_size'] ?? null,
            'quantity' => $qty,
            'unit_price' => $unitPrice,
            'billing_case' => $unitPrice,
            'mrp_case' => $mrpCase,
            'line_total' => $lineTotal,
            'line_mrp' => $lineMrp,
            'item_gross' => $lineTotal,
            'item_savings' => 0.0,
            'item_final' => $lineTotal,
            'stock' => $stock,
            'available_stock' => $stock,
            'availability_status' => $productExists ? ($availStatus ?: 'Available') : 'Unavailable',
            'stock_valid' => $stockValid,
        ];
    }

    $subtotal = round($subtotal, 2);
    $totalMrp = round($totalMrp, 2);
    $estimatedMargin = round(max(0.0, $totalMrp - $subtotal), 2);

    return [
        'salesman_id' => $salesmanId,
        'salesman_name' => $salesmanName,
        'retailer_id' => $detectedRetailerId,
        'items_count' => count($items),
        'total_cases' => $totalCases,
        'total_units' => $totalCases,
        'subtotal' => $subtotal,
        'total_mrp' => $totalMrp,
        'estimated_margin' => $estimatedMargin,
        'has_stock_issue' => $hasStockIssue,
        'items' => $items,
        'summary' => [
            'gross_total' => $subtotal,
            'total_savings' => 0.0,
            'net_payable' => $subtotal,
            'total_cases' => $totalCases,
            'total_mrp' => $totalMrp,
        ],
    ];
};

$upsertProduct = static function (int $productId, int $quantity, int $retailerId, string $mode) use (
    $db,
    $userId,
    $salesmanId,
    $sessionId,
    $hasStock,
    $loadProductForUpdate
): void {
    $product = $loadProductForUpdate($productId);
    $stock = (int)$product['_effective_stock'];
    $unitPrice = (float)$product['_effective_price'];
    $name = (string)$product['name'];

    $find = $db->prepare(
        'SELECT id, product_quantity
           FROM salesman_cart
          WHERE user_id = ? AND retailer_id = ? AND product_id = ?
          ORDER BY id ASC
            FOR UPDATE'
    );
    $find->bind_param('iii', $userId, $retailerId, $productId);
    $find->execute();
    $existingRows = $find->get_result()->fetch_all(MYSQLI_ASSOC) ?: [];
    $find->close();

    $existingQty = 0;
    foreach ($existingRows as $r) {
        $existingQty += (int)$r['product_quantity'];
    }

    $newQty = $mode === 'add' ? ($existingQty + $quantity) : $quantity;
    if ($newQty > 100000) {
        throw new DomainException('Quantity must not exceed 100000 cases.', 422);
    }
    if ($hasStock && $newQty > $stock) {
        $remaining = max(0, $stock - ($mode === 'add' ? $existingQty : 0));
        throw new DomainException("Only {$remaining} case(s) are available for this product.", 409);
    }

    if ($existingRows) {
        $firstId = (int)$existingRows[0]['id'];
        $upd = $db->prepare(
            'UPDATE salesman_cart
                SET product_quantity = ?, product_name = ?, price = ?, billing_case = ?,
                    session_id = ?, salesman_id = ?
              WHERE id = ? AND user_id = ?'
        );
        $upd->bind_param('isddsiii', $newQty, $name, $unitPrice, $unitPrice, $sessionId, $salesmanId, $firstId, $userId);
        $upd->execute();
        $upd->close();

        if (count($existingRows) > 1) {
            $dupIds = array_map(static fn(array $r): int => (int)$r['id'], array_slice($existingRows, 1));
            $placeholders = implode(',', array_fill(0, count($dupIds), '?'));
            $types = str_repeat('i', count($dupIds)) . 'i';
            $params = array_merge($dupIds, [$userId]);
            $del = $db->prepare("DELETE FROM salesman_cart WHERE id IN ({$placeholders}) AND user_id = ?");
            dist_mobile_bind($del, $types, $params);
            $del->execute();
            $del->close();
        }
    } else {
        $ins = $db->prepare(
            'INSERT INTO salesman_cart
                (session_id, user_id, salesman_id, retailer_id, product_id, product_name, price, billing_case, product_quantity)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)'
        );
        $ins->bind_param('siiiisddi', $sessionId, $userId, $salesmanId, $retailerId, $productId, $name, $unitPrice, $unitPrice, $newQty);
        $ins->execute();
        $ins->close();
    }
};

$deleteProductRow = static function (int $productId, ?int $retailerId) use ($db, $userId): int {
    if ($retailerId !== null) {
        $stmt = $db->prepare('DELETE FROM salesman_cart WHERE user_id = ? AND retailer_id = ? AND product_id = ?');
        $stmt->bind_param('iii', $userId, $retailerId, $productId);
    } else {
        $stmt = $db->prepare('DELETE FROM salesman_cart WHERE user_id = ? AND product_id = ?');
        $stmt->bind_param('ii', $userId, $productId);
    }
    $stmt->execute();
    $deleted = $stmt->affected_rows;
    $stmt->close();
    return max(0, $deleted);
};

// ── 4. Request Dispatch ────────────────────────────────────
$method = strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET');

$input = $_POST;
$rawBody = file_get_contents('php://input');
if (is_string($rawBody) && trim($rawBody) !== '') {
    $json = json_decode($rawBody, true);
    if (is_array($json)) {
        $input = array_merge($input, $json);
    }
}

$hasExplicitRetailer = array_key_exists('retailer_id', $input) || array_key_exists('retailer_id', $_GET);
$retailerId = max(0, (int)($input['retailer_id'] ?? ($_GET['retailer_id'] ?? 0)));

if ($method === 'GET') {
    $filter = ($hasExplicitRetailer && $retailerId > 0) ? $retailerId : null;
    ok($getCart($filter), 'Salesman cart loaded successfully.');
}

if ($method !== 'POST') {
    fail('Method not allowed.', 405);
}

$action = strtolower(trim((string)($input['action'] ?? ($_GET['action'] ?? ''))));
if ($action === '') {
    $action = 'add';
}
if ($action === 'add_to_cart') {
    $action = 'add';
}

if ($action === 'get') {
    $filter = ($hasExplicitRetailer && $retailerId > 0) ? $retailerId : null;
    ok($getCart($filter), 'Salesman cart loaded successfully.');
}

try {
    if ($retailerId > 0) {
        $validateRetailer($retailerId);
    }

    $db->begin_transaction();

    // ── CLEAR / DISCARD ────────────────────────────────────
    if ($action === 'clear' || $action === 'discard') {
        if ($hasExplicitRetailer && $retailerId > 0) {
            $stmt = $db->prepare('DELETE FROM salesman_cart WHERE user_id = ? AND retailer_id = ?');
            $stmt->bind_param('ii', $userId, $retailerId);
        } else {
            $stmt = $db->prepare('DELETE FROM salesman_cart WHERE user_id = ?');
            $stmt->bind_param('i', $userId);
        }
        $stmt->execute();
        $deleted = max(0, $stmt->affected_rows);
        $stmt->close();
        $db->commit();

        $filter = ($hasExplicitRetailer && $retailerId > 0) ? $retailerId : null;
        ok([
            'removed_items' => $deleted,
            'cart' => $getCart($filter),
        ], 'Salesman cart cleared.');
    }

    // ── REMOVE / DELETE ────────────────────────────────────
    if ($action === 'remove' || $action === 'delete') {
        $cartId = (int)($input['cart_item_id'] ?? ($input['cart_id'] ?? ($input['id'] ?? 0)));
        $productId = (int)($input['product_id'] ?? 0);

        if ($cartId > 0) {
            $stmt = $db->prepare('DELETE FROM salesman_cart WHERE id = ? AND user_id = ?');
            $stmt->bind_param('ii', $cartId, $userId);
            $stmt->execute();
            $deleted = max(0, $stmt->affected_rows);
            $stmt->close();
        } elseif ($productId > 0) {
            $deleted = $deleteProductRow($productId, $hasExplicitRetailer ? $retailerId : null);
        } else {
            throw new DomainException('cart_item_id or product_id is required.', 422);
        }

        $db->commit();
        $filter = ($hasExplicitRetailer && $retailerId > 0) ? $retailerId : null;
        ok([
            'removed_rows' => $deleted,
            'cart' => $getCart($filter),
        ], 'Cart item removed.');
    }

    // ── PLUS / MINUS (INCREMENT / DECREMENT) ───────────────
    if (in_array($action, ['plus', 'minus', 'increment', 'decrement'], true)) {
        $isPlus = in_array($action, ['plus', 'increment'], true);
        $step = (int)($input['quantity'] ?? ($input['qty'] ?? ($input['step'] ?? 1)));
        if ($step <= 0 || $step > 100000) {
            throw new DomainException('Step quantity must be between 1 and 100000.', 422);
        }

        $cartId = (int)($input['cart_item_id'] ?? ($input['cart_id'] ?? ($input['id'] ?? 0)));
        $productId = (int)($input['product_id'] ?? 0);

        $row = null;
        if ($cartId > 0) {
            $st = $db->prepare('SELECT id, retailer_id, product_id, product_quantity FROM salesman_cart WHERE id = ? AND user_id = ? LIMIT 1 FOR UPDATE');
            $st->bind_param('ii', $cartId, $userId);
            $st->execute();
            $row = $st->get_result()->fetch_assoc();
            $st->close();
        } elseif ($productId > 0) {
            if ($hasExplicitRetailer) {
                $st = $db->prepare('SELECT id, retailer_id, product_id, product_quantity FROM salesman_cart WHERE user_id = ? AND retailer_id = ? AND product_id = ? LIMIT 1 FOR UPDATE');
                $st->bind_param('iii', $userId, $retailerId, $productId);
            } else {
                $st = $db->prepare('SELECT id, retailer_id, product_id, product_quantity FROM salesman_cart WHERE user_id = ? AND product_id = ? ORDER BY id ASC LIMIT 1 FOR UPDATE');
                $st->bind_param('ii', $userId, $productId);
            }
            $st->execute();
            $row = $st->get_result()->fetch_assoc();
            $st->close();
        } else {
            throw new DomainException('cart_id or product_id is required.', 422);
        }

        if (!$row) {
            if ($isPlus && $productId > 0) {
                $upsertProduct($productId, $step, $retailerId, 'set');
                $db->commit();
                $filter = ($hasExplicitRetailer && $retailerId > 0) ? $retailerId : null;
                ok(['cart' => $getCart($filter)], 'Product added to salesman cart.');
            }
            throw new DomainException('Item not found in cart.', 404);
        }

        $targetCartId = (int)$row['id'];
        $targetRetailerId = (int)$row['retailer_id'];
        $targetProductId = (int)$row['product_id'];
        $currentQty = (int)$row['product_quantity'];
        $nextQty = $isPlus ? ($currentQty + $step) : ($currentQty - $step);

        if ($nextQty <= 0) {
            $minOne = filter_var($input['min_one'] ?? false, FILTER_VALIDATE_BOOLEAN);
            if ($minOne) {
                $nextQty = 1;
            } else {
                $del = $db->prepare('DELETE FROM salesman_cart WHERE id = ? AND user_id = ?');
                $del->bind_param('ii', $targetCartId, $userId);
                $del->execute();
                $del->close();
                $db->commit();
                $filter = ($hasExplicitRetailer && $retailerId > 0) ? $retailerId : null;
                ok(['cart' => $getCart($filter)], 'Cart item removed.');
            }
        }

        $upsertProduct($targetProductId, $nextQty, $targetRetailerId, 'set');
        $db->commit();

        $filter = ($hasExplicitRetailer && $retailerId > 0) ? $retailerId : null;
        ok(['cart' => $getCart($filter)], $isPlus ? 'Quantity increased.' : 'Quantity decreased.');
    }

    // ── SET RETAILER ON EXISTING CART ──────────────────────
    if ($action === 'set_retailer') {
        if ($retailerId <= 0) {
            throw new DomainException('A valid retailer_id is required.', 422);
        }

        $st = $db->prepare('SELECT id, retailer_id, product_id, product_quantity FROM salesman_cart WHERE user_id = ? ORDER BY id ASC FOR UPDATE');
        $st->bind_param('i', $userId);
        $st->execute();
        $rows = $st->get_result()->fetch_all(MYSQLI_ASSOC) ?: [];
        $st->close();

        $mergedByProduct = [];
        foreach ($rows as $r) {
            $pid = (int)$r['product_id'];
            $mergedByProduct[$pid] = ($mergedByProduct[$pid] ?? 0) + (int)$r['product_quantity'];
        }

        $del = $db->prepare('DELETE FROM salesman_cart WHERE user_id = ?');
        $del->bind_param('i', $userId);
        $del->execute();
        $del->close();

        foreach ($mergedByProduct as $pid => $qty) {
            if ($qty > 0) {
                $upsertProduct($pid, $qty, $retailerId, 'set');
            }
        }

        $db->commit();
        ok(['cart' => $getCart($retailerId)], 'Retailer updated on salesman cart.');
    }

    // ── ADD / UPDATE / SET ─────────────────────────────────
    if (!in_array($action, ['add', 'update', 'set'], true)) {
        throw new DomainException('Unsupported cart action. Use add, update, set, plus, minus, remove, clear or set_retailer.', 422);
    }

    $itemsInput = $input['items'] ?? null;
    if (is_string($itemsInput) && trim($itemsInput) !== '') {
        $decoded = json_decode($itemsInput, true);
        if (is_array($decoded)) {
            $itemsInput = $decoded;
        }
    }

    if (is_array($itemsInput) && !empty($itemsInput) && empty($input['product_id']) && empty($input['cart_item_id']) && empty($input['cart_id'])) {
        if (count($itemsInput) > 100) {
            throw new DomainException('A cart request can contain at most 100 items.', 422);
        }
        foreach ($itemsInput as $line) {
            if (!is_array($line)) {
                throw new DomainException('Each item must be an object with product_id and quantity.', 422);
            }
            $pid = (int)($line['product_id'] ?? $line['id'] ?? 0);
            $qty = (int)($line['quantity'] ?? $line['qty'] ?? $line['product_quantity'] ?? 1);
            if ($pid <= 0) {
                throw new DomainException('A valid product_id is required for every item.', 422);
            }
            if ($action === 'add' && ($qty <= 0 || $qty > 100000)) {
                throw new DomainException('Quantity must be between 1 and 100000 cases.', 422);
            }
            if ($action !== 'add' && ($qty < 0 || $qty > 100000)) {
                throw new DomainException('Quantity must be between 0 and 100000 cases.', 422);
            }
            if ($qty === 0) {
                $deleteProductRow($pid, $hasExplicitRetailer ? $retailerId : null);
            } else {
                $upsertProduct($pid, $qty, $retailerId, $action === 'add' ? 'add' : 'set');
            }
        }
        $db->commit();
        $filter = ($hasExplicitRetailer && $retailerId > 0) ? $retailerId : null;
        ok(['cart' => $getCart($filter)], $action === 'add' ? 'Products added to salesman cart.' : 'Salesman cart updated.');
    }

    // Single-item add/update/set
    $cartId = (int)($input['cart_item_id'] ?? ($input['cart_id'] ?? ($input['id'] ?? 0)));
    $productId = (int)($input['product_id'] ?? 0);
    $rawQty = $input['quantity'] ?? ($input['qty'] ?? ($input['product_quantity'] ?? null));

    if ($rawQty === null || $rawQty === '') {
        if ($action === 'add') {
            $rawQty = 1;
        } else {
            throw new DomainException('quantity is required.', 422);
        }
    }
    $quantity = (int)$rawQty;

    $targetRetailerId = $retailerId;
    if ($productId <= 0 && $cartId > 0) {
        $st = $db->prepare('SELECT retailer_id, product_id FROM salesman_cart WHERE id = ? AND user_id = ? LIMIT 1 FOR UPDATE');
        $st->bind_param('ii', $cartId, $userId);
        $st->execute();
        $row = $st->get_result()->fetch_assoc();
        $st->close();
        if (!$row) {
            throw new DomainException('Cart item was not found.', 404);
        }
        $productId = (int)$row['product_id'];
        $targetRetailerId = (int)$row['retailer_id'];
    } elseif (!$hasExplicitRetailer && $action !== 'add' && $productId > 0) {
        $st = $db->prepare('SELECT retailer_id FROM salesman_cart WHERE user_id = ? AND product_id = ? ORDER BY id ASC LIMIT 1 FOR UPDATE');
        $st->bind_param('ii', $userId, $productId);
        $st->execute();
        $row = $st->get_result()->fetch_assoc();
        $st->close();
        if ($row) {
            $targetRetailerId = (int)$row['retailer_id'];
        }
    }

    if ($productId <= 0) {
        throw new DomainException('A valid product_id is required.', 422);
    }
    if ($action === 'add' && ($quantity <= 0 || $quantity > 100000)) {
        throw new DomainException('Quantity must be between 1 and 100000 cases.', 422);
    }
    if ($action !== 'add' && ($quantity < 0 || $quantity > 100000)) {
        throw new DomainException('Quantity must be between 0 and 100000 cases.', 422);
    }

    if ($action !== 'add' && $quantity === 0) {
        $deleted = $deleteProductRow($productId, $hasExplicitRetailer ? $targetRetailerId : null);
        $db->commit();
        $filter = ($hasExplicitRetailer && $retailerId > 0) ? $retailerId : null;
        ok([
            'removed_rows' => $deleted,
            'cart' => $getCart($filter),
        ], 'Cart item removed.');
    }

    $upsertProduct($productId, $quantity, $targetRetailerId, $action === 'add' ? 'add' : 'set');
    $db->commit();

    $filter = ($hasExplicitRetailer && $retailerId > 0) ? $retailerId : null;
    ok(
        ['cart' => $getCart($filter)],
        $action === 'add' ? 'Product added to salesman cart.' : 'Cart quantity updated.'
    );
} catch (DomainException $e) {
    try {
        $db->rollback();
    } catch (\Throwable $ignored) {
    }
    $code = $e->getCode();
    fail($e->getMessage(), ($code >= 400 && $code <= 499) ? $code : 422);
} catch (\Throwable $e) {
    try {
        $db->rollback();
    } catch (\Throwable $ignored) {
    }
    error_log('[ozie-api salesman cart] ' . get_class($e) . ': ' . $e->getMessage() . ' @ ' . $e->getFile() . ':' . $e->getLine());
    fail('Unable to update salesman cart. Please try again.', 500);
}
