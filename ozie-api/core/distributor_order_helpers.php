<?php
if (!defined('OZIE_API')) { http_response_code(403); exit; }

/** Shared helpers for authenticated distributor catalog/cart/checkout APIs. */
function ozie_dist_order_context(): array
{
    $user = require_auth();
    $userId = (int)($user['id'] ?? 0);
    if ($userId <= 0) fail('Invalid authenticated user.', 401);

    $db = db();
    $stmt = $db->prepare('SELECT * FROM distributor WHERE user_id = ? LIMIT 1');
    $stmt->bind_param('i', $userId);
    $stmt->execute();
    $dist = $stmt->get_result()->fetch_assoc() ?: null;
    $stmt->close();

    $role = strtolower(trim((string)($user['user_type'] ?? '')));
    if ($role !== 'distributor' && !$dist) {
        fail('This endpoint is available to distributor accounts only.', 403);
    }
    if (!$dist) fail('Distributor profile was not found for this account.', 404);
    if (strtolower((string)($dist['status'] ?? 'active')) !== 'active') {
        fail('This distributor account is inactive.', 403);
    }

    return [$db, $user, $userId, $dist];
}

function ozie_dist_order_bind(mysqli_stmt $stmt, string $types, array &$params): void
{
    if ($types === '') return;
    $refs = [&$types];
    foreach ($params as &$value) $refs[] = &$value;
    unset($value);
    if (!call_user_func_array([$stmt, 'bind_param'], $refs)) {
        throw new RuntimeException('Unable to bind distributor order query.');
    }
}

function ozie_dist_order_photo_url(?string $photo): ?string
{
    $photo = trim((string)$photo);
    if ($photo === '') return null;
    if (preg_match('#^https?://#i', $photo)) return $photo;
    $base = rtrim((string)config('public_base_url', ''), '/');
    if ($base === '') {
        $host = (string)($_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com');
        $base = 'https://' . $host;
    }
    return $base . '/uploads/' . rawurlencode(basename($photo));
}

/** Normalize MRP case using the same double-multiplication correction as the website cart. */
function ozie_dist_order_calc_mrp_case(array $row, float $billingCase): float
{
    $units = max(1, (int)($row['units'] ?? $row['units_per_case'] ?? 1));
    $rawCase = (float)($row['mrp_case'] ?? 0);
    // The inventory schema stores MRP per bottle as mrp_bottle; old rows may expose mrp.
    $rawBottle = (float)($row['mrp_bottle'] ?? $row['mrp'] ?? 0);

    if ($rawBottle > 0 && ($rawCase <= 0 || $rawCase > ($rawBottle * $units * 2))) {
        $mrpCase = $rawBottle * $units;
    } elseif ($rawCase > 0) {
        $ratio = $billingCase > 0 ? ($rawCase / $billingCase) : 0;
        if ($billingCase > 0 && $ratio >= ($units * 0.90) && $ratio <= ($units * 1.10)) {
            $mrpCase = $rawBottle > 0 ? ($rawBottle * $units) : ($billingCase * 1.20);
        } elseif ($billingCase > 0 && $units > 1 && $ratio > ($units * 1.5)) {
            $mrpCase = $rawCase / $units;
        } else {
            $mrpCase = $rawCase;
        }
    } elseif ($rawBottle > 0) {
        $mrpCase = $rawBottle * $units;
    } else {
        $mrpCase = $billingCase * 1.20;
    }

    if ($mrpCase < $billingCase) {
        $mrpCase = $rawBottle > 0 ? ($rawBottle * $units) : ($billingCase * 1.20);
    }
    return round(max(0, $mrpCase), 2);
}

function ozie_dist_order_get_cart(mysqli $db, int $userId): array
{
    $stmt = $db->prepare(
        'SELECT c.id AS cart_item_id, c.product_id, c.product_name AS cart_product_name,
                c.product_quantity, mi.name, mi.brand, mi.photo, mi.category_id, mi.units,
                mi.packing_type, mi.unit_size, mi.billing_case, mi.price, mi.mrp_case,
                mi.mrp_bottle, mi.stock, mi.availability_status
         FROM distributor_cart c
         LEFT JOIN manufacturer_inventory mi ON mi.id = c.product_id
         WHERE c.user_id = ? ORDER BY c.id DESC'
    );
    $stmt->bind_param('i', $userId);
    $stmt->execute();
    $result = $stmt->get_result();
    $items = [];
    $totalCases = 0;
    $totalAmount = 0.0;
    $totalMrp = 0.0;
    $hasStockIssue = false;

    while ($row = $result->fetch_assoc()) {
        $qty = max(0, (int)$row['product_quantity']);
        $billing = (float)($row['billing_case'] ?? 0);
        if ($billing <= 0) $billing = (float)($row['price'] ?? 0);
        $units = max(1, (int)($row['units'] ?? 1));
        $mrpCase = ozie_dist_order_calc_mrp_case($row, $billing);
        $stock = (int)($row['stock'] ?? 0);
        $available = strtolower(trim((string)($row['availability_status'] ?? 'available'))) === 'available' && $stock > 0;
        $line = round($billing * $qty, 2);
        $lineMrp = round($mrpCase * $qty, 2);
        if (!$available || $qty > $stock) $hasStockIssue = true;
        $totalCases += $qty;
        $totalAmount += $line;
        $totalMrp += $lineMrp;
        $items[] = [
            'cart_item_id' => (int)$row['cart_item_id'],
            'product_id' => (int)$row['product_id'],
            'product_name' => (string)($row['name'] ?: $row['cart_product_name']),
            'brand' => (string)($row['brand'] ?? ''),
            'photo_url' => ozie_dist_order_photo_url($row['photo'] ?? null),
            'category_id' => (int)($row['category_id'] ?? 0),
            'units_per_case' => $units,
            'packing_type' => $row['packing_type'] ?? null,
            'unit_size' => $row['unit_size'] ?? null,
            'quantity' => $qty,
            'available_stock' => $stock,
            'billing_case' => round($billing, 2),
            'mrp_case' => round($mrpCase, 2),
            'line_total' => $line,
            'line_mrp' => $lineMrp,
            'availability_status' => $row['availability_status'] ?? 'Unavailable',
            'stock_valid' => $available && $qty <= $stock,
        ];
    }
    $stmt->close();

    return [
        'items' => $items,
        'items_count' => count($items),
        'total_cases' => $totalCases,
        'subtotal' => round($totalAmount, 2),
        'total_mrp' => round($totalMrp, 2),
        'estimated_margin' => round(max(0, $totalMrp - $totalAmount), 2),
        'has_stock_issue' => $hasStockIssue,
    ];
}

function ozie_dist_order_code_parts(array $dist, int $userId): array
{
    $code = trim((string)($dist['distributor_code'] ?? $dist['code'] ?? $dist['distributor_id'] ?? ''));
    if ($code === '') $code = '1234';
    $first = strtoupper(substr($code, 0, 1));
    $zoneMap = [
        '1'=>'N','2'=>'S','3'=>'E','4'=>'W','5'=>'C','6'=>'N','7'=>'S','8'=>'E','9'=>'W','0'=>'C',
        'N'=>'N','S'=>'S','E'=>'E','W'=>'W','C'=>'C','A'=>'N','B'=>'S','D'=>'E','F'=>'W','G'=>'C'
    ];
    $zone = $zoneMap[$first] ?? 'N';
    $digits = preg_replace('/[^0-9]/', '', $code);
    if (strlen($digits) >= 4) $last4 = substr($digits, -4);
    elseif ($digits !== '') $last4 = str_pad($digits, 4, '0', STR_PAD_LEFT);
    else $last4 = str_pad((string)$userId, 4, '0', STR_PAD_LEFT);
    return [$zone, $last4];
}

function ozie_dist_order_generate_number(mysqli $db, string $zone, string $last4): string
{
    $pattern = "INV-{$zone}-{$last4}-%";
    $stmt = $db->prepare('SELECT order_number FROM manufacturer_orders WHERE order_number LIKE ? ORDER BY id DESC LIMIT 1 FOR UPDATE');
    $stmt->bind_param('s', $pattern);
    $stmt->execute();
    $last = $stmt->get_result()->fetch_assoc();
    $stmt->close();
    $sequence = 1;
    if ($last && preg_match('/-(\d+)$/', (string)$last['order_number'], $match)) {
        $sequence = ((int)$match[1]) + 1;
    }
    for ($attempt = 0; $attempt < 1000; $attempt++, $sequence++) {
        $candidate = sprintf('INV-%s-%s-%05d', $zone, $last4, $sequence);
        $check = $db->prepare('SELECT id FROM manufacturer_orders WHERE order_number = ? LIMIT 1');
        $check->bind_param('s', $candidate);
        $check->execute();
        $exists = $check->get_result()->fetch_assoc();
        $check->close();
        if (!$exists) return $candidate;
    }
    throw new RuntimeException('Unable to allocate a unique distributor order number.');
}
