<?php
/**
 * Ozie API — Retailer Cart
 * Endpoint:
 *   GET  /v1/retailer/cart
 *   POST /v1/retailer/cart (Actions: plus, minus, delete, discard, apply_coupon, remove_coupon)
 */

if (!defined('OZIE_API')) {
    http_response_code(403);
    header('Content-Type: application/json; charset=utf-8');
    header('X-Content-Type-Options: nosniff');
    echo '{"success":false,"message":"Direct access is not permitted.","data":null,"errors":null}';
    exit;
}

// ── 0. Response Helpers ────────────────────────────────────
if (!function_exists('ok')) { 
    function ok($data=null, $msg='OK'){
        http_response_code(200);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(['success'=>true,'message'=>$msg,'data'=>$data,'errors'=>null], JSON_UNESCAPED_SLASHES);
        exit;
    } 
}
if (!function_exists('fail')) { 
    function fail($msg='Error', $code=400, $errors=null){
        http_response_code($code);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(['success'=>false,'message'=>$msg,'data'=>null,'errors'=>$errors], JSON_UNESCAPED_SLASHES);
        exit;
    } 
}

// ── 1. Database Connection Resolver ───────────────────────
$db = null;
if (function_exists('db')) {
    try { $db = db(); } catch (\Throwable $e) {}
}
if (!$db && isset($GLOBALS['conn'])) {
    $db = $GLOBALS['conn'];
}
if (!$db) {
    $siteRootDb = dirname(__DIR__, 3) . '/db.php';
    if (file_exists($siteRootDb)) {
        @include_once $siteRootDb;
        $db = $conn ?? ($con ?? null);
    }
}

// ── 2. Universal Bulletproof Query Helpers ─────────────────
if (!function_exists('safe_exec')) {
    function safe_exec($db, string $sql, array $params = []): bool {
        if (!$db) return false;
        try { 
            if ($db instanceof PDO) { 
                $stmt = $db->prepare($sql); 
                return $stmt->execute($params); 
            }
            if ($db instanceof mysqli) { 
                if (empty($params)) return (bool)$db->query($sql);
                $escapedSql = $sql; 
                foreach ($params as $val) { 
                    $rep = is_numeric($val) ? (string)$val : (is_null($val) ? "NULL" : "'" . mysqli_real_escape_string($db, (string)$val) . "'");
                    $pos = strpos($escapedSql, '?'); 
                    if ($pos !== false) $escapedSql = substr_replace($escapedSql, $rep, $pos, 1); 
                } 
                return (bool)$db->query($escapedSql); 
            }
        } catch (\Throwable $e) {
            error_log("[Cart Exec Error] " . $e->getMessage() . " | SQL: " . $sql);
        } 
        return false;
    }
}

if (!function_exists('safe_query')) {
    function safe_query($db, string $sql, array $params = []): array {
        if (!$db) return [];
        try { 
            if ($db instanceof PDO) { 
                $stmt = $db->prepare($sql); 
                $stmt->execute($params); 
                return $stmt->fetchAll(PDO::FETCH_ASSOC) ?: []; 
            }
            if ($db instanceof mysqli) { 
                if (empty($params)) {
                    $res = $db->query($sql);
                    return ($res instanceof mysqli_result) ? ($res->fetch_all(MYSQLI_ASSOC) ?: []) : [];
                }
                $escapedSql = $sql; 
                foreach ($params as $val) { 
                    $rep = is_numeric($val) ? (string)$val : (is_null($val) ? "NULL" : "'" . mysqli_real_escape_string($db, (string)$val) . "'");
                    $pos = strpos($escapedSql, '?'); 
                    if ($pos !== false) $escapedSql = substr_replace($escapedSql, $rep, $pos, 1); 
                } 
                $res = $db->query($escapedSql); 
                return ($res instanceof mysqli_result) ? ($res->fetch_all(MYSQLI_ASSOC) ?: []) : []; 
            }
        } catch (\Throwable $e) {
            error_log("[Cart Query Error] " . $e->getMessage() . " | SQL: " . $sql);
        } 
        return [];
    }
}

if (!function_exists('safe_one')) {
    function safe_one($db, string $sql, array $params = []): ?array {
        $rows = safe_query($db, $sql, $params);
        return !empty($rows) ? $rows[0] : null;
    }
}

// ── 3. Authentication & Scope ──────────────────────────────
$user = require_auth();
if (is_object($user)) {
    $user = (array)$user;
}

$userId = (int)($user['id'] ?? $user['user_id'] ?? $user['uid'] ?? 0);
if ($userId <= 0) {
    fail('Authentication required.', 401);
}

// Read JSON input or form body for POST operations
$input = $_POST;
$rawBody = file_get_contents('php://input');
if (!empty($rawBody)) { 
    $json = json_decode($rawBody, true); 
    if (is_array($json)) {
        $input = array_merge($input, $json); 
    }
}

$action = strtolower(trim($input['action'] ?? ($_GET['action'] ?? 'get')));

// ── 4. POST ACTIONS (+, -, delete, discard, coupon) ─────────
if ($_SERVER['REQUEST_METHOD'] === 'POST' || !empty($action) && $action !== 'get') {
    
    // ACTION: Discard Entire Cart
    if ($action === 'discard') {
        safe_exec($db, "DELETE FROM retailer_cart WHERE user_id = ?", [$userId]);
        safe_exec($db, "UPDATE retailer SET applied_coupon = NULL WHERE user_id = ?", [$userId]);
        ok(null, 'Cart discarded successfully. All items removed.');
    }

    // ACTION: Remove Single Item
    if ($action === 'delete') {
        $cartId = (int)($input['cart_id'] ?? 0);
        if ($cartId <= 0) fail('Cart ID is required.', 422);

        safe_exec($db, "DELETE FROM retailer_cart WHERE id = ? AND user_id = ?", [$cartId, $userId]);
        ok(null, 'Item removed from cart.');
    }

    // ACTION: Increase or Decrease Quantity
    if ($action === 'plus' || $action === 'minus') {
        $cartId = (int)($input['cart_id'] ?? 0);
        if ($cartId <= 0) fail('Cart ID is required.', 422);

        $item = safe_one($db, "
            SELECT rc.product_quantity, rc.is_return_claim, p.stock 
            FROM retailer_cart rc 
            LEFT JOIN products p ON rc.product_id = p.id 
            WHERE rc.id = ? AND rc.user_id = ?
        ", [$cartId, $userId]);
        
        if (!$item) fail('Item not found in cart.', 404);
        if ((int)$item['is_return_claim'] === 1) fail('Cannot modify quantity of free return replacement items.', 400);
        
        if ($action === 'plus') {
            if ($item['product_quantity'] + 1 > $item['stock']) {
                fail('Maximum available stock limit reached.', 400);
            }
            safe_exec($db, "UPDATE retailer_cart SET product_quantity = product_quantity + 1 WHERE id = ?", [$cartId]);
            ok(null, 'Quantity increased.');
        } else {
            safe_exec($db, "UPDATE retailer_cart SET product_quantity = GREATEST(1, product_quantity - 1) WHERE id = ?", [$cartId]);
            ok(null, 'Quantity decreased.');
        }
    }

    // ACTION: Apply Coupon Code
    if ($action === 'apply_coupon') {
        $code = strtoupper(trim($input['coupon_code'] ?? ''));
        if (empty($code)) fail('Coupon code is required.', 422);

        $scheme = safe_one($db, "
            SELECT id FROM schemes 
            WHERE coupon_code = ? 
              AND status = 'active' 
              AND CURRENT_DATE() BETWEEN start_date AND end_date
        ", [$code]);

        if (!$scheme) fail('Invalid or expired coupon code.', 400);
        
        safe_exec($db, "UPDATE retailer SET applied_coupon = ? WHERE user_id = ?", [$code, $userId]);
        ok(['coupon_code' => $code], 'Coupon applied successfully.');
    }

    // ACTION: Remove Coupon Code
    if ($action === 'remove_coupon') {
        safe_exec($db, "UPDATE retailer SET applied_coupon = NULL WHERE user_id = ?", [$userId]);
        ok(null, 'Coupon removed successfully.');
    }
}

// ── 5. GET: FETCH CART DETAILS & CALCULATIONS ──────────────
$protocol = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https://' : 'http://';
$siteBaseUrl = $protocol . ($_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com') . '/';

$ret = safe_one($db, "SELECT category, applied_coupon FROM retailer WHERE user_id = ?", [$userId]);
$retailerCategory = $ret['category'] ?? 'ALL';
$appliedCoupon    = $ret['applied_coupon'] ?? null;

$cartItems = safe_query($db, "
    SELECT rc.*, 
           p.stock, p.mrp_bottle, p.price as catalog_price, p.photo 
    FROM retailer_cart rc 
    JOIN products p ON rc.product_id = p.id 
    WHERE rc.user_id = ?
    ORDER BY rc.is_return_claim DESC, rc.id DESC
", [$userId]);

$formattedItems = [];
$grossTotal = 0.0; 
$totalSavings = 0.0; 
$netPayable = 0.0; 
$creditDays = 0;

foreach ($cartItems as $item) {
    $qty = (int)$item['product_quantity'];
    $price = (float)($item['price'] > 0 ? $item['price'] : $item['catalog_price']);
    $isReturn = (int)($item['is_return_claim'] ?? 0) === 1;
    
    $itemGross = $qty * $price;
    $itemSaving = 0.0;
    $itemFinal = 0.0;
    
    if ($isReturn) {
        $itemGross = 0; 
        $itemFinal = 0;
    } else {
        // Evaluate schemes logic placeholder (Full logic applies on checkout/confirm endpoint)
        // For mobile API, basic totals are returned
        $itemFinal = $itemGross;
    }
    
    $grossTotal += $itemGross;
    $totalSavings += $itemSaving;
    $netPayable += $itemFinal;

    $formattedItems[] = [
        'cart_id'      => (int)$item['id'],
        'product_id'   => (int)$item['product_id'],
        'product_name' => (string)$item['product_name'],
        'quantity'     => $qty,
        'unit_price'   => $price,
        'item_gross'   => $itemGross,
        'item_savings' => $itemSaving,
        'item_final'   => $itemFinal,
        'is_return'    => $isReturn,
        'stock'        => (int)$item['stock'],
        'photo_url'    => !empty($item['photo']) ? $siteBaseUrl . 'uploads/' . $item['photo'] : null,
    ];
}

ok([
    'items_count' => count($formattedItems),
    'items'       => $formattedItems,
    'summary'     => [
        'gross_total'   => $grossTotal,
        'total_savings' => $totalSavings,
        'net_payable'   => $netPayable,
        'credit_days'   => $creditDays,
        'applied_coupon'=> $appliedCoupon
    ]
], 'Cart loaded successfully.');