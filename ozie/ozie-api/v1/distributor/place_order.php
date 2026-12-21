<?php
if (!defined('OZIE_API')) fail('Direct access is not permitted.', 403);
require_once __DIR__ . '/../../core/distributor_order_helpers.php';
[$db, $user, $userId, $dist] = ozie_dist_order_context();
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

if ($method === 'GET') {
    $cart = ozie_dist_order_get_cart($db, $userId);
    ok([
        'distributor' => [
            'user_id' => $userId,
            'distributor_id' => (int)$dist['id'],
            'name' => (string)($dist['name'] ?? $user['name'] ?? ''),
            'email' => (string)($dist['email'] ?? $user['email'] ?? ''),
            'mobile' => (string)($dist['mobile'] ?? $user['mobile'] ?? ''),
            'address' => (string)($dist['address'] ?? ''),
            'city' => (string)($dist['city'] ?? ''),
            'state' => (string)($dist['state'] ?? ''),
        ],
        'cart' => $cart,
        'payment' => [
            'payment_method' => 'Online',
            'payment_status' => 'Pending',
            'requires_server_verification' => true,
        ],
    ], 'Distributor checkout preview loaded successfully.');
}
if ($method !== 'POST') fail('Method not allowed.', 405);

$body = json_body();
$paymentMethod = strtolower(trim((string)($body['payment_method'] ?? 'online')));
if (!in_array($paymentMethod, ['online', 'razorpay'], true)) {
    fail('Currently only Online payment is supported for distributor manufacturer orders.', 422, ['payment_method' => 'Use Online.']);
}

// Current website checkout labels the payment screen as Razorpay but its code
// explicitly simulates success/failure in the browser; it does not verify a
// real gateway signature on the server. Therefore this API never trusts a
// client-supplied payment_status_verified/is_paid flag and never marks an
// order Paid/Approved. It creates a Pending order; payment confirmation must
// be added through a provider signature-verification endpoint before invoicing.

$read = static function (array $src, string $key, string $fallback = ''): string {
    $value = $src[$key] ?? $fallback;
    return is_scalar($value) ? trim((string)$value) : $fallback;
};
$billAddress = $read($body, 'bill_address', (string)($dist['address'] ?? ''));
$billCity = $read($body, 'bill_city', (string)($dist['city'] ?? ''));
$billState = $read($body, 'bill_state', (string)($dist['state'] ?? ''));
$billPincode = $read($body, 'bill_pincode', (string)($dist['pincode'] ?? ''));
$billContact = $read($body, 'bill_contactnumber', (string)($dist['mobile'] ?? $user['mobile'] ?? ''));
$shipName = $read($body, 'shipping_name', (string)($dist['name'] ?? $user['name'] ?? ''));
$shipAddress = $read($body, 'shipping_address', $billAddress);
$shipCity = $read($body, 'shipping_city', $billCity);
$shipState = $read($body, 'shipping_state', $billState);
$shipPincode = $read($body, 'shipping_pincode', $billPincode);
$shipContact = $read($body, 'shipping_contact', $billContact);
$notes = $read($body, 'order_notes', '');

$required = [
    'bill_address' => $billAddress,
    'bill_city' => $billCity,
    'bill_state' => $billState,
    'bill_pincode' => $billPincode,
    'bill_contactnumber' => $billContact,
    'shipping_name' => $shipName,
    'shipping_address' => $shipAddress,
    'shipping_city' => $shipCity,
    'shipping_state' => $shipState,
    'shipping_pincode' => $shipPincode,
    'shipping_contact' => $shipContact,
];
$missing = [];
foreach ($required as $field => $value) if ($value === '') $missing[$field] = 'This field is required.';
if ($missing) fail('Please provide complete billing and delivery details.', 422, $missing);
if (strlen($notes) > 4000) fail('Order notes are too long.', 422, ['order_notes' => 'Maximum 4000 characters.']);

if (array_key_exists('items', $body) && !is_array($body['items'])) {
    fail('items must be an array of product_id and quantity objects.', 422, ['items' => 'Expected an array.']);
}
$itemsInput = $body['items'] ?? null;
$fromCart = !is_array($itemsInput) || count($itemsInput) === 0;
$requested = [];
if (!$fromCart) {
    if (count($itemsInput) > 100) fail('An order can contain at most 100 distinct input lines.', 422);
    foreach ($itemsInput as $index => $line) {
        if (!is_array($line)) fail('Invalid order item.', 422, ['items.' . $index => 'Each item must be an object.']);
        $productId = (int)($line['product_id'] ?? 0);
        $qty = (int)($line['quantity'] ?? $line['product_quantity'] ?? 0);
        if ($productId <= 0 || $qty <= 0 || $qty > 100000) {
            fail('Invalid order item.', 422, ['items.' . $index => 'Provide a valid product_id and quantity between 1 and 100000.']);
        }
        $requested[$productId] = ($requested[$productId] ?? 0) + $qty;
    }
} else {
    $cartStmt = $db->prepare('SELECT product_id, SUM(product_quantity) AS quantity FROM distributor_cart WHERE user_id = ? GROUP BY product_id ORDER BY product_id');
    $cartStmt->bind_param('i', $userId);
    $cartStmt->execute();
    $cartRes = $cartStmt->get_result();
    while ($row = $cartRes->fetch_assoc()) {
        $requested[(int)$row['product_id']] = (int)$row['quantity'];
    }
    $cartStmt->close();
}
if (!$requested) fail('Your distributor cart is empty. Add products before placing an order.', 422);
ksort($requested, SORT_NUMERIC);

$orderId = 0;
$orderNumber = '';
$orderItems = [];
$totalCases = 0;
$totalAmount = 0.0;
$totalMrp = 0.0;
$orderNumberLock = null;
$orderNumberLockAcquired = false;

try {
    $db->begin_transaction();

    // Serialize order-number generation for this distributor.
    $lockDist = $db->prepare('SELECT id FROM distributor WHERE user_id = ? LIMIT 1 FOR UPDATE');
    $lockDist->bind_param('i', $userId);
    $lockDist->execute();
    $lockedDist = $lockDist->get_result()->fetch_assoc();
    $lockDist->close();
    if (!$lockedDist) throw new DomainException('Distributor profile was not found.', 404);

    // Lock each inventory row and calculate amounts from server-side prices only.
    $productStmt = $db->prepare('SELECT id, name, brand, price, billing_case, mrp_case, mrp_bottle, units, stock, availability_status FROM manufacturer_inventory WHERE id = ? LIMIT 1 FOR UPDATE');
    foreach ($requested as $productId => $qty) {
        $productStmt->bind_param('i', $productId);
        $productStmt->execute();
        $p = $productStmt->get_result()->fetch_assoc();
        if (!$p) throw new DomainException('Product ID ' . $productId . ' was not found in manufacturer inventory.', 404);
        if (strtolower(trim((string)($p['availability_status'] ?? 'available'))) !== 'available') {
            throw new DomainException((string)$p['name'] . ' is currently unavailable.', 409);
        }
        $stock = (int)$p['stock'];
        if ($stock <= 0 || $qty > $stock) {
            throw new DomainException('Only ' . max(0, $stock) . ' case(s) of ' . (string)$p['name'] . ' are currently available.', 409);
        }
        $price = (float)($p['billing_case'] ?? 0);
        if ($price <= 0) $price = (float)($p['price'] ?? 0);
        if ($price <= 0) throw new DomainException('Billing price is missing for ' . (string)$p['name'] . '.', 409);
        $units = max(1, (int)($p['units'] ?? 1));
        $mrpCase = ozie_dist_order_calc_mrp_case($p, $price);
        $subtotal = round($price * $qty, 2);
        $totalCases += $qty;
        $totalAmount += $subtotal;
        $totalMrp += round($mrpCase * $qty, 2);
        $orderItems[] = [
            'product_id' => (int)$productId,
            'product_name' => (string)$p['name'],
            'brand' => (string)($p['brand'] ?? ''),
            'product_code' => 'PRD-' . str_pad((string)$productId, 4, '0', STR_PAD_LEFT),
            'quantity' => $qty,
            'available_stock_at_order' => $stock,
            'unit_price' => round($price, 2),
            'subtotal' => $subtotal,
        ];
    }
    $productStmt->close();

    [$zone, $last4] = ozie_dist_order_code_parts($dist, $userId);
    // MySQL advisory lock also protects distributors sharing a legacy/default code.
    $orderNumberLock = 'ozie_dist_po_' . substr(hash('sha256', $zone . '-' . $last4), 0, 40);
    $orderLockStmt = $db->prepare('SELECT GET_LOCK(?, 10) AS lock_acquired');
    $orderLockStmt->bind_param('s', $orderNumberLock);
    $orderLockStmt->execute();
    $lockResult = $orderLockStmt->get_result()->fetch_assoc();
    $orderLockStmt->close();
    $orderNumberLockAcquired = (int)($lockResult['lock_acquired'] ?? 0) === 1;
    if (!$orderNumberLockAcquired) throw new DomainException('Order number allocation is busy. Please retry in a few seconds.', 503);

    $orderNumber = ozie_dist_order_generate_number($db, $zone, $last4);
    $distributorName = trim((string)($dist['name'] ?? $user['name'] ?? ('Distributor #' . $userId)));

    $insert = $db->prepare(
        "INSERT INTO manufacturer_orders (
            order_number, distributor_id, distributor_name, total_items, total_amount,
            payment_method, payment_status, order_status,
            bill_address, bill_city, bill_state, bill_pincode, bill_contactnumber,
            shipping_name, shipping_address, shipping_city, shipping_state, shipping_pincode, shipping_contact,
            notes, created_at
         ) VALUES (?, ?, ?, ?, ?, 'Online', 'Pending', 'Pending', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NOW())"
    );
    $insert->bind_param(
        'sisidssssssssssss',
        $orderNumber, $userId, $distributorName, $totalCases, $totalAmount,
        $billAddress, $billCity, $billState, $billPincode, $billContact,
        $shipName, $shipAddress, $shipCity, $shipState, $shipPincode, $shipContact, $notes
    );
    $insert->execute();
    $orderId = (int)$db->insert_id;
    $insert->close();

    $itemInsert = $db->prepare('INSERT INTO manufacturer_order_items (order_id, product_id, product_name, product_code, price, quantity, subtotal, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, NOW())');
    foreach ($orderItems as $item) {
        $productId = (int)$item['product_id'];
        $productName = $item['product_name'];
        $productCode = $item['product_code'];
        $price = (float)$item['unit_price'];
        $quantity = (int)$item['quantity'];
        $subtotal = (float)$item['subtotal'];
        $itemInsert->bind_param('iissdid', $orderId, $productId, $productName, $productCode, $price, $quantity, $subtotal);
        $itemInsert->execute();
    }
    $itemInsert->close();

    // Keep the cart until payment is verified. Manufacturer notifications are sent only after capture.

    $db->commit();
    if ($orderNumberLockAcquired && $orderNumberLock !== null) {
        try {
            $release = $db->prepare('SELECT RELEASE_LOCK(?)');
            $release->bind_param('s', $orderNumberLock);
            $release->execute();
            $release->close();
            $orderNumberLockAcquired = false;
        } catch (Throwable $releaseError) {
            // The transaction is already committed; do not report a false order failure.
            error_log('[ozie-api distributor place-order] order-number lock release failed: ' . $releaseError->getMessage());
        }
    }
} catch (DomainException $e) {
    try { $db->rollback(); } catch (Throwable $ignored) {}
    if ($orderNumberLockAcquired && $orderNumberLock !== null) {
        try { $release = $db->prepare('SELECT RELEASE_LOCK(?)'); $release->bind_param('s', $orderNumberLock); $release->execute(); $release->close(); } catch (Throwable $ignored) {}
    }
    fail($e->getMessage(), $e->getCode() >= 400 && $e->getCode() <= 499 ? $e->getCode() : ($e->getCode() === 503 ? 503 : 422));
} catch (Throwable $e) {
    try { $db->rollback(); } catch (Throwable $ignored) {}
    if ($orderNumberLockAcquired && $orderNumberLock !== null) {
        try { $release = $db->prepare('SELECT RELEASE_LOCK(?)'); $release->bind_param('s', $orderNumberLock); $release->execute(); $release->close(); } catch (Throwable $ignored) {}
    }
    error_log('[ozie-api distributor place-order] ' . get_class($e) . ': ' . $e->getMessage());
    fail('Unable to place distributor order. Please try again.', 500);
}

ok([
    'order_id' => $orderId,
    'order_number' => $orderNumber,
    'invoice_number' => null,
    'invoice_available' => false,
    'distributor_id' => (int)$dist['id'],
    'distributor_user_id' => $userId,
    'total_items' => $totalCases,
    'items_count' => count($orderItems),
    'total_amount' => round($totalAmount, 2),
    'total_mrp' => round($totalMrp, 2),
    'estimated_margin' => round(max(0, $totalMrp - $totalAmount), 2),
    'payment_method' => 'Online',
    'payment_status' => 'Pending',
    'payment_required' => true,
    'order_status' => 'Pending',
    'items' => $orderItems,
    'payment_create_api' => '/ozie-api/index.php?route=v1/distributor/payments/create',
    'payment_verify_api' => '/ozie-api/index.php?route=v1/distributor/payments/verify',
    'payment_status_api' => '/ozie-api/index.php?route=v1/distributor/payments/status&order_id=' . $orderId,
    'next_step' => 'Create a Razorpay payment order, complete payment in the app, then submit the Razorpay payment signature to the verify endpoint. The cart is retained until payment verification succeeds.',
], 'Distributor order submitted. Payment is pending verification.', 201);
