<?php
/**
 * Ozie API — Salesman AI Voice to Order
 * Endpoints:
 *   GET  /v1/salesman/voice_order   (retailers, payment_methods, status, or ?query= search)
 *   POST /v1/salesman/voice_order   (Actions: process_audio, process_text, preview, search_products, confirm)
 *
 * Auth: Bearer Token (Salesman)
 */

if (!defined('OZIE_API')) {
    http_response_code(403);
    exit('Direct access not permitted.');
}

require_once dirname(__DIR__, 2) . '/core/openai.php';
require_once dirname(__DIR__, 2) . '/core/distributor_mobile_helpers.php';

$conn = db();
if (!$conn instanceof mysqli) {
    fail('Database connection unavailable.', 500);
}

// ── 1. Authentication & Salesman Resolution ────────────────
$user = require_auth();
if (is_object($user)) {
    $user = (array) $user;
}

$uid = (int) ($user['id'] ?? $user['user_id'] ?? 0);
$userType = strtolower(trim((string) ($user['user_type'] ?? $user['role'] ?? '')));
if ($uid <= 0) {
    fail('Authentication required.', 401);
}

$smCols = dist_mobile_table_columns($conn, 'salesman');
$smSelect = ['id', 'user_id'];
foreach (['name', 'distributor_id'] as $col) {
    if (isset($smCols[$col])) {
        $smSelect[] = $col;
    }
}
$smStmt = $conn->prepare('SELECT ' . implode(', ', $smSelect) . ' FROM salesman WHERE user_id = ? LIMIT 1');
$smStmt->bind_param('i', $uid);
$smStmt->execute();
$salesmanRow = $smStmt->get_result()->fetch_assoc();
$smStmt->close();

if (!$salesmanRow && $userType !== 'salesman') {
    fail('Only salesman accounts can access Salesman Voice Order API.', 403);
}
if (!$salesmanRow) {
    fail('Salesman profile not found for this account.', 404);
}

$salesmanId = (int) $salesmanRow['id'];
$salesmanName = trim((string) ($salesmanRow['name'] ?? $user['name'] ?? 'Salesman'));
$salesmanDistributorId = (int) ($salesmanRow['distributor_id'] ?? 0);

// ── 2. Helpers ─────────────────────────────────────────────
$protocol = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https://' : 'http://';
$host = $_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com';
$siteBaseUrl = $protocol . $host . '/';

$resolveMediaUrl = static function (?string $path) use ($siteBaseUrl): string {
    $p = trim((string) $path);
    if ($p === '') return '';
    if (preg_match('#^https?://#i', $p)) return $p;
    return $siteBaseUrl . 'uploads/' . ltrim($p, '/');
};

$loadRetailers = static function () use ($conn, $salesmanId): array {
    $out = [];
    $seenIds = [];

    if (dist_mobile_table_exists($conn, 'vendor_data_sheet')) {
        $st = $conn->prepare(
            "SELECT id AS retailer_id, shop_name, license_vendor_name, contact_number,
                    building_number, street_name, area_locality, city, state, pincode,
                    full_address, exact_location, outlet_type, final_status, tl_review_status
               FROM vendor_data_sheet
              WHERE salesman_id = ?
              ORDER BY id DESC
              LIMIT 200"
        );
        $st->bind_param('i', $salesmanId);
        $st->execute();
        $rows = $st->get_result()->fetch_all(MYSQLI_ASSOC) ?: [];
        $st->close();

        foreach ($rows as $r) {
            $rid = (int) ($r['retailer_id'] ?? 0);
            if ($rid <= 0 || isset($seenIds[$rid])) continue;
            $seenIds[$rid] = true;
            $full = trim((string) ($r['full_address'] ?? $r['exact_location'] ?? ''));
            if ($full === '') {
                $full = implode(', ', array_filter([
                    trim((string) ($r['building_number'] ?? '')),
                    trim((string) ($r['street_name'] ?? '')),
                    trim((string) ($r['area_locality'] ?? '')),
                    trim((string) ($r['city'] ?? '')),
                    trim((string) ($r['state'] ?? '')),
                    trim((string) ($r['pincode'] ?? '')),
                ], static fn(string $s): bool => $s !== ''));
            }
            $out[] = [
                'retailer_id' => $rid,
                'shop_name' => (string) ($r['shop_name'] ?? ''),
                'license_vendor_name' => (string) ($r['license_vendor_name'] ?? ''),
                'contact_number' => (string) ($r['contact_number'] ?? ''),
                'address' => [
                    'area_locality' => (string) ($r['area_locality'] ?? ''),
                    'city' => (string) ($r['city'] ?? ''),
                    'state' => (string) ($r['state'] ?? ''),
                    'pincode' => (string) ($r['pincode'] ?? ''),
                    'full_address' => $full,
                ],
                'outlet_type' => (string) ($r['outlet_type'] ?? ''),
                'final_status' => (string) ($r['final_status'] ?? ''),
                'tl_review_status' => (string) ($r['tl_review_status'] ?? ''),
            ];
        }
    }

    if (empty($out) && dist_mobile_table_exists($conn, 'retailer')) {
        $rCols = dist_mobile_table_columns($conn, 'retailer');
        if (isset($rCols['salesman_id'])) {
            $st = $conn->prepare(
                "SELECT id, user_id, name, shop_name, mobile, address, city, state, pincode, status
                   FROM retailer
                  WHERE salesman_id = ?
                  ORDER BY id DESC
                  LIMIT 200"
            );
            $st->bind_param('i', $salesmanId);
            $st->execute();
            $rows = $st->get_result()->fetch_all(MYSQLI_ASSOC) ?: [];
            $st->close();

            foreach ($rows as $r) {
                $rid = (int) ($r['user_id'] ?? $r['id'] ?? 0);
                if ($rid <= 0 || isset($seenIds[$rid])) continue;
                $seenIds[$rid] = true;
                $out[] = [
                    'retailer_id' => $rid,
                    'shop_name' => trim((string) ($r['shop_name'] ?? '')) ?: (string) ($r['name'] ?? ''),
                    'license_vendor_name' => (string) ($r['name'] ?? ''),
                    'contact_number' => (string) ($r['mobile'] ?? ''),
                    'address' => [
                        'city' => (string) ($r['city'] ?? ''),
                        'state' => (string) ($r['state'] ?? ''),
                        'pincode' => (string) ($r['pincode'] ?? ''),
                        'full_address' => (string) ($r['address'] ?? ''),
                    ],
                    'final_status' => (string) ($r['status'] ?? 'approved'),
                ];
            }
        }
    }

    return $out;
};

$loadCatalog = static function (int $retailerId = 0) use ($conn, $resolveMediaUrl): array {
    $rows = [];
    $sql = "SELECT p.id, p.name, p.brand, p.unit_size, p.packing_type, p.photo,
                   p.price, p.billing_case, p.availability_status, p.master_product_id
              FROM products p
             WHERE (p.availability_status IS NULL OR p.availability_status != 'Hidden')
             ORDER BY CASE p.availability_status WHEN 'Available' THEN 1 ELSE 2 END, p.id DESC
             LIMIT 400";
    $res = $conn->query($sql);
    if ($res instanceof mysqli_result) {
        while ($p = $res->fetch_assoc()) {
            $billing = (float) ($p['billing_case'] ?? 0);
            $base = (float) ($p['price'] ?? 0);
            $price = $billing > 0 ? $billing : $base;
            $photo = trim((string) ($p['photo'] ?? ''));
            $rows[] = [
                'id' => (int) $p['id'],
                'name' => (string) ($p['name'] ?? ''),
                'brand' => (string) ($p['brand'] ?? ''),
                'unit_size' => trim((string) ($p['unit_size'] ?? '')),
                'packing_type' => trim((string) ($p['packing_type'] ?? '')),
                'image_url' => $photo !== '' ? $resolveMediaUrl($photo) : '',
                'price' => round($price, 2),
                'master_product_id' => (int) ($p['master_product_id'] ?? 0),
            ];
        }
    }
    return $rows;
};

$searchCatalog = static function (string $query) use ($conn, $resolveMediaUrl): array {
    $q = trim($query);
    if ($q === '') {
        $sql = "SELECT id, name, brand, unit_size, packing_type, photo, price, billing_case
                  FROM products
                 WHERE (availability_status IS NULL OR availability_status != 'Hidden')
                 ORDER BY CASE availability_status WHEN 'Available' THEN 1 ELSE 2 END, id DESC
                 LIMIT 40";
        $st = $conn->prepare($sql);
    } else {
        $like = '%' . $q . '%';
        $sql = "SELECT id, name, brand, unit_size, packing_type, photo, price, billing_case
                  FROM products
                 WHERE (availability_status IS NULL OR availability_status != 'Hidden')
                   AND (name LIKE ? OR brand LIKE ? OR unit_size LIKE ? OR CAST(id AS CHAR) LIKE ?)
                 ORDER BY CASE availability_status WHEN 'Available' THEN 1 ELSE 2 END, id DESC
                 LIMIT 40";
        $st = $conn->prepare($sql);
        $st->bind_param('ssss', $like, $like, $like, $like);
    }
    $st->execute();
    $res = $st->get_result();
    $products = [];
    while ($p = $res->fetch_assoc()) {
        $billing = (float) ($p['billing_case'] ?? 0);
        $base = (float) ($p['price'] ?? 0);
        $photo = trim((string) ($p['photo'] ?? ''));
        $products[] = [
            'id' => (int) $p['id'],
            'name' => (string) ($p['name'] ?? ''),
            'brand' => (string) ($p['brand'] ?? ''),
            'unit_size' => trim((string) ($p['unit_size'] ?? '')),
            'packing_type' => trim((string) ($p['packing_type'] ?? '')),
            'image_url' => $photo !== '' ? $resolveMediaUrl($photo) : '',
            'price' => round($billing > 0 ? $billing : $base, 2),
        ];
    }
    $st->close();
    return $products;
};

$buildDraft = static function (array $rawItems, array $catalog, array $meta = []): array {
    $byId = [];
    foreach ($catalog as $p) {
        $byId[(int) $p['id']] = $p;
    }

    $items = [];
    $subtotal = 0.0;
    foreach ($rawItems as $row) {
        if (!is_array($row)) continue;
        $pid = (int) ($row['product_id'] ?? $row['id'] ?? 0);
        $qty = max(1, (int) ($row['quantity'] ?? $row['qty'] ?? $row['product_quantity'] ?? 1));
        $spoken = trim((string) ($row['spoken_name'] ?? $row['extracted_name'] ?? $row['name'] ?? ''));

        if ($pid > 0 && isset($byId[$pid])) {
            $p = $byId[$pid];
            $price = (float) $p['price'];
            $lineTotal = round($price * $qty, 2);
            $subtotal += $lineTotal;
            $items[] = [
                'product_id' => $pid,
                'product_name' => $p['name'],
                'name' => $p['name'],
                'spoken_name' => $spoken !== '' ? $spoken : $p['name'],
                'brand' => $p['brand'],
                'unit_size' => $p['unit_size'],
                'packing_type' => $p['packing_type'],
                'image_url' => $p['image_url'],
                'price' => $price,
                'quantity' => $qty,
                'product_quantity' => $qty,
                'line_total' => $lineTotal,
                'matched' => true,
            ];
        } else {
            $items[] = [
                'product_id' => 0,
                'product_name' => '',
                'name' => '',
                'spoken_name' => $spoken !== '' ? $spoken : 'Unknown item',
                'price' => 0.0,
                'quantity' => $qty,
                'product_quantity' => $qty,
                'line_total' => 0.0,
                'matched' => false,
            ];
        }
    }

    $subtotal = round($subtotal, 2);
    return [
        'items' => $items,
        'transcript' => (string) ($meta['transcript'] ?? ''),
        'order_notes' => (string) ($meta['order_notes'] ?? ''),
        'retailer_id' => (int) ($meta['retailer_id'] ?? 0),
        'retailer_name' => (string) ($meta['retailer_name'] ?? ''),
        'payment_method' => (string) ($meta['payment_method'] ?? ''),
        'subtotal' => $subtotal,
        'discount' => 0.0,
        'total' => $subtotal,
        'net_payable' => $subtotal,
    ];
};

// ── 3. Input Parser ────────────────────────────────────────
$input = $_POST;
$rawBody = file_get_contents('php://input');
if (is_string($rawBody) && trim($rawBody) !== '') {
    $json = json_decode($rawBody, true);
    if (is_array($json)) {
        $input = array_merge($input, $json);
    }
}

$action = strtolower(trim((string) ($input['action'] ?? ($_GET['action'] ?? ''))));
$retailerIdParam = (int) ($input['retailer_id'] ?? ($_GET['retailer_id'] ?? 0));
$paymentMethods = ['Credit', 'Cash on Delivery', 'Cash', 'Online'];

try {
    // ── ACTION: PROCESS AUDIO ──────────────────────────────
    if ($action === 'process_audio') {
        $apiKey = ozie_require_openai_key('OpenAI is not configured on the server.', 500);
        $decodedAudio = ozie_voice_decode_audio_input($input);
        if (!$decodedAudio) {
            fail('No valid audio file or base64 audio data provided.', 422);
        }

        try {
            $transcript = ozie_openai_transcribe_audio($decodedAudio['file'], $apiKey);
        } finally {
            if (!empty($decodedAudio['temp_path']) && is_file($decodedAudio['temp_path'])) {
                @unlink($decodedAudio['temp_path']);
            }
        }

        $catalog = $loadCatalog($retailerIdParam);
        $retailers = $loadRetailers();
        $extracted = ozie_openai_extract_voice_order($transcript, $catalog, $apiKey, $retailers);

        $resolvedRetailerId = $retailerIdParam > 0 ? $retailerIdParam : (int) ($extracted['retailer_id'] ?? 0);
        $resolvedRetailerName = (string) ($extracted['retailer_name'] ?? '');
        if ($resolvedRetailerId > 0 && $resolvedRetailerName === '') {
            foreach ($retailers as $r) {
                if ((int) ($r['retailer_id'] ?? 0) === $resolvedRetailerId) {
                    $resolvedRetailerName = (string) ($r['shop_name'] ?? '');
                    break;
                }
            }
        }

        $draft = $buildDraft($extracted['items'] ?? [], $catalog, [
            'transcript' => $extracted['hinglish_transcript'] ?? $transcript,
            'order_notes' => $extracted['order_notes'] ?? '',
            'retailer_id' => $resolvedRetailerId,
            'retailer_name' => $resolvedRetailerName,
            'payment_method' => $extracted['payment_method'] ?? '',
        ]);

        ok([
            'transcript' => $draft['transcript'],
            'order_notes' => $draft['order_notes'],
            'retailer_id' => $draft['retailer_id'],
            'retailer_name' => $draft['retailer_name'],
            'payment_method' => $draft['payment_method'],
            'draft' => $draft,
        ], 'Voice order transcribed and processed successfully.');
    }

    // ── ACTION: PROCESS TEXT ───────────────────────────────
    if ($action === 'process_text') {
        $transcript = trim((string) ($input['transcript'] ?? ($input['text'] ?? ($input['prompt'] ?? ''))));
        if ($transcript === '' || mb_strlen($transcript) > 3000) {
            fail('The order text must contain between 1 and 3,000 characters.', 422);
        }

        $apiKey = ozie_require_openai_key('OpenAI is not configured on the server.', 500);
        $catalog = $loadCatalog($retailerIdParam);
        $retailers = $loadRetailers();
        $extracted = ozie_openai_extract_voice_order($transcript, $catalog, $apiKey, $retailers);

        $resolvedRetailerId = $retailerIdParam > 0 ? $retailerIdParam : (int) ($extracted['retailer_id'] ?? 0);
        $resolvedRetailerName = (string) ($extracted['retailer_name'] ?? '');
        $draft = $buildDraft($extracted['items'] ?? [], $catalog, [
            'transcript' => $extracted['hinglish_transcript'] ?? $transcript,
            'order_notes' => $extracted['order_notes'] ?? '',
            'retailer_id' => $resolvedRetailerId,
            'retailer_name' => $resolvedRetailerName,
            'payment_method' => $extracted['payment_method'] ?? '',
        ]);

        ok([
            'transcript' => $draft['transcript'],
            'order_notes' => $draft['order_notes'],
            'retailer_id' => $draft['retailer_id'],
            'retailer_name' => $draft['retailer_name'],
            'payment_method' => $draft['payment_method'],
            'draft' => $draft,
        ], 'Order text extracted and processed successfully.');
    }

    // ── ACTION: PREVIEW ────────────────────────────────────
    if ($action === 'preview') {
        $rawItems = $input['items'] ?? [];
        if (is_string($rawItems)) {
            $rawItems = json_decode($rawItems, true);
        }
        if (!is_array($rawItems)) {
            fail('Invalid order items list.', 422);
        }

        $catalog = $loadCatalog($retailerIdParam);
        $draft = $buildDraft($rawItems, $catalog, [
            'transcript' => (string) ($input['transcript'] ?? ''),
            'order_notes' => (string) ($input['order_notes'] ?? ''),
            'retailer_id' => $retailerIdParam,
            'payment_method' => (string) ($input['payment_method'] ?? ''),
        ]);

        ok(['draft' => $draft], 'Order preview updated successfully.');
    }

    // ── ACTION: SEARCH PRODUCTS ────────────────────────────
    if ($action === 'search_products' || ($action === '' && isset($_GET['query']))) {
        $query = trim((string) ($input['query'] ?? ($_GET['query'] ?? '')));
        $products = $searchCatalog($query);
        ok([
            'query' => $query,
            'count' => count($products),
            'products' => $products,
        ], 'Products loaded.');
    }

    // ── ACTION: CONFIRM (Place Retailer Order for Salesman) ─
    if ($action === 'confirm') {
        $retailerId = (int) ($input['retailer_id'] ?? 0);
        if ($retailerId <= 0) {
            fail('Please select a retailer first.', 422);
        }

        $rawItems = $input['items'] ?? [];
        if (is_string($rawItems)) {
            $rawItems = json_decode($rawItems, true);
        }
        if (!is_array($rawItems) || empty($rawItems)) {
            fail('No items provided to confirm.', 422);
        }

        $methodRaw = strtolower(trim((string) ($input['payment_method'] ?? 'Credit')));
        $methodMap = [
            'credit' => 'Credit',
            'credit limit' => 'Credit',
            'cash on delivery' => 'Cash on Delivery',
            'cod' => 'Cash on Delivery',
            'cash' => 'Cash',
            'online' => 'Online',
        ];
        $paymentMethod = $methodMap[$methodRaw] ?? 'Credit';
        $orderNotes = trim((string) ($input['order_notes'] ?? ($input['notes'] ?? '')));

        // Resolve retailer account (retailer table or vendor_data_sheet)
        $retailerRow = null;
        if (dist_mobile_table_exists($conn, 'retailer')) {
            $st = $conn->prepare('SELECT * FROM retailer WHERE user_id = ? OR id = ? LIMIT 1');
            $st->bind_param('ii', $retailerId, $retailerId);
            $st->execute();
            $retailerRow = $st->get_result()->fetch_assoc();
            $st->close();
        }

        $vendorRow = null;
        if (dist_mobile_table_exists($conn, 'vendor_data_sheet')) {
            $st = $conn->prepare('SELECT * FROM vendor_data_sheet WHERE id = ? LIMIT 1');
            $st->bind_param('i', $retailerId);
            $st->execute();
            $vendorRow = $st->get_result()->fetch_assoc();
            $st->close();

            if (!$retailerRow && $vendorRow && dist_mobile_table_exists($conn, 'retailer')) {
                $phone = preg_replace('/\D+/', '', (string) ($vendorRow['contact_number'] ?? ''));
                if ($phone !== '') {
                    $st = $conn->prepare('SELECT * FROM retailer WHERE mobile = ? LIMIT 1');
                    $st->bind_param('s', $phone);
                    $st->execute();
                    $retailerRow = $st->get_result()->fetch_assoc();
                    $st->close();
                }
            }
        }

        if (!$retailerRow && !$vendorRow) {
            fail('Selected retailer was not found.', 404);
        }

        $orderUserId = (int) ($retailerRow['user_id'] ?? $retailerRow['id'] ?? $retailerId);
        $retailerName = trim((string) (
            $input['shipping_name']
            ?? ($vendorRow['shop_name'] ?? '')
            ?: ($retailerRow['shop_name'] ?? $retailerRow['name'] ?? 'Retailer')
        ));

        $billAddress = trim((string) ($input['bill_address'] ?? ($vendorRow['full_address'] ?? $retailerRow['address'] ?? '')));
        $billCity = trim((string) ($input['bill_city'] ?? ($vendorRow['city'] ?? $retailerRow['city'] ?? '')));
        $billState = trim((string) ($input['bill_state'] ?? ($vendorRow['state'] ?? $retailerRow['state'] ?? '')));
        $billPincode = trim((string) ($input['bill_pincode'] ?? ($vendorRow['pincode'] ?? $retailerRow['pincode'] ?? '')));
        $billContact = trim((string) ($input['bill_contactnumber'] ?? ($vendorRow['contact_number'] ?? $retailerRow['mobile'] ?? '')));
        $billGst = trim((string) ($retailerRow['gst'] ?? ''));
        $shipName = $retailerName;
        $shipAddress = trim((string) ($input['shipping_address'] ?? $billAddress));
        $shipCity = trim((string) ($input['shipping_city'] ?? $billCity));
        $shipState = trim((string) ($input['shipping_state'] ?? $billState));
        $shipPincode = trim((string) ($input['shipping_pincode'] ?? $billPincode));
        $shipContact = trim((string) ($input['shipping_contact'] ?? $billContact));

        // Resolve server-side product prices & compute totals
        $normalized = [];
        $totalAmount = 0.0;
        $pStmt = $conn->prepare('SELECT id, name, price, billing_case, master_product_id FROM products WHERE id = ? LIMIT 1');
        foreach ($rawItems as $line) {
            if (!is_array($line)) continue;
            $pid = (int) ($line['product_id'] ?? $line['id'] ?? 0);
            $qty = (int) ($line['quantity'] ?? $line['qty'] ?? $line['product_quantity'] ?? 0);
            if ($pid <= 0 || $qty <= 0) continue;

            $pStmt->bind_param('i', $pid);
            $pStmt->execute();
            $pRow = $pStmt->get_result()->fetch_assoc();
            if (!$pRow) {
                $pStmt->close();
                fail("Product ID $pid not found.", 422);
            }
            $billing = (float) ($pRow['billing_case'] ?? 0);
            $unitPrice = $billing > 0 ? $billing : (float) ($pRow['price'] ?? 0);
            $lineTotal = round($unitPrice * $qty, 2);
            $totalAmount += $lineTotal;
            $normalized[] = [
                'product_id' => $pid,
                'product_name' => (string) $pRow['name'],
                'quantity' => $qty,
                'unit_price' => round($unitPrice, 2),
                'line_total' => $lineTotal,
                'master_product_id' => (int) ($pRow['master_product_id'] ?? 0),
            ];
        }
        $pStmt->close();

        if (empty($normalized)) {
            fail('No valid matched products provided to confirm.', 422);
        }
        $totalAmount = round($totalAmount, 2);

        // Resolve distributor user_id
        $distributorUserId = 0;
        if ($salesmanDistributorId > 0) {
            $dSt = $conn->prepare("SELECT user_id FROM distributor WHERE id = ? OR user_id = ? LIMIT 1");
            $dSt->bind_param('ii', $salesmanDistributorId, $salesmanDistributorId);
            $dSt->execute();
            $dRow = $dSt->get_result()->fetch_assoc();
            $dSt->close();
            $distributorUserId = (int) ($dRow['user_id'] ?? 0);
        }
        if ($distributorUserId <= 0 && !empty($retailerRow['distributor_id'])) {
            $rd = (int) $retailerRow['distributor_id'];
            $dSt = $conn->prepare("SELECT user_id FROM distributor WHERE id = ? OR user_id = ? LIMIT 1");
            $dSt->bind_param('ii', $rd, $rd);
            $dSt->execute();
            $dRow = $dSt->get_result()->fetch_assoc();
            $dSt->close();
            $distributorUserId = (int) ($dRow['user_id'] ?? 0);
        }
        if ($distributorUserId <= 0) {
            $dRes = $conn->query("SELECT user_id FROM distributor WHERE user_id > 0 AND LOWER(COALESCE(status, 'active')) = 'active' ORDER BY id ASC LIMIT 1");
            $dRow = $dRes ? $dRes->fetch_assoc() : null;
            $distributorUserId = (int) ($dRow['user_id'] ?? 0);
        }

        $today = date('Y-m-d');
        $creditDays = max(0, (int) ($retailerRow['credit_duration'] ?? 0));
        $dueDate = date('Y-m-d', strtotime('+' . $creditDays . ' days'));
        $poNumber = 'PO-SM-' . date('YmdHis') . '-' . random_int(100, 999);
        $invoiceStatus = 'Pending Approval';
        $paymentStatus = $paymentMethod === 'Online' ? 'Paid' : 'Pending';
        $paymentDoneBy = 'salesman';

        $roCols = dist_mobile_table_columns($conn, 'retailer_orders');
        $poCols = dist_mobile_table_columns($conn, 'purchase_orders');

        $conn->begin_transaction();
        try {
            $roData = [
                'user_id' => $orderUserId,
                'invoice_number' => $poNumber,
                'invoice_date' => $today,
                'invoice_status' => $invoiceStatus,
                'payment_status' => $paymentStatus,
                'payment_method' => $paymentMethod,
                'payment_date' => $today,
                'bill_address' => $billAddress,
                'bill_city' => $billCity,
                'bill_state' => $billState,
                'bill_pincode' => $billPincode,
                'bill_contactnumber' => $billContact,
                'bill_gst' => $billGst,
                'due_date' => $dueDate,
                'total' => $totalAmount,
                'shipping_name' => $shipName,
                'shipping_address' => $shipAddress,
                'shipping_city' => $shipCity,
                'shipping_state' => $shipState,
                'shipping_pincode' => $shipPincode,
                'shipping_contact' => $shipContact,
                'payment_done_by' => $paymentDoneBy,
                'salesman_id' => $salesmanId,
                'notes' => $orderNotes,
                'order_notes' => $orderNotes,
            ];
            $roData = array_intersect_key($roData, $roCols);
            $roKeys = array_keys($roData);
            $roQuoted = array_map(static fn(string $c): string => "`$c`", $roKeys);
            $roPlaceholders = array_fill(0, count($roKeys), '?');
            if (isset($roCols['created_at'])) {
                $roQuoted[] = '`created_at`';
                $roPlaceholders[] = 'NOW()';
            }
            $roSql = 'INSERT INTO retailer_orders (' . implode(',', $roQuoted) . ') VALUES (' . implode(',', $roPlaceholders) . ')';
            $roTypes = '';
            $roVals = [];
            foreach ($roData as $v) {
                $roTypes .= is_int($v) ? 'i' : (is_float($v) ? 'd' : 's');
                $roVals[] = $v;
            }
            $roStmt = $conn->prepare($roSql);
            dist_mobile_bind($roStmt, $roTypes, $roVals);
            $roStmt->execute();
            $orderId = (int) $conn->insert_id;
            $roStmt->close();
            if ($orderId <= 0) {
                throw new RuntimeException('Failed to create retailer order.');
            }

            $itemStmt = $conn->prepare(
                'INSERT INTO retailer_order_details (order_id, product_id, product_name, product_price, product_quantity, product_totalprice)
                 VALUES (?, ?, ?, ?, ?, ?)'
            );
            foreach ($normalized as $it) {
                $itemStmt->bind_param(
                    'iisdid',
                    $orderId,
                    $it['product_id'],
                    $it['product_name'],
                    $it['unit_price'],
                    $it['quantity'],
                    $it['line_total']
                );
                $itemStmt->execute();
            }
            $itemStmt->close();

            if ($distributorUserId > 0 && !empty($poCols)) {
                $poData = [
                    'po_number' => $poNumber,
                    'order_id' => $orderId,
                    'retailer_id' => $orderUserId,
                    'distributor_id' => $distributorUserId,
                    'salesman_id' => $salesmanId,
                    'total_amount' => $totalAmount,
                    'payment_method' => $paymentMethod,
                    'payment_status' => 'Pending',
                    'po_status' => 'pending',
                    'po_date' => $today,
                    'notes' => $orderNotes,
                ];
                $poData = array_intersect_key($poData, $poCols);
                $poKeys = array_keys($poData);
                $poQuoted = array_map(static fn(string $c): string => "`$c`", $poKeys);
                $poPlaceholders = array_fill(0, count($poKeys), '?');
                if (isset($poCols['created_at'])) {
                    $poQuoted[] = '`created_at`';
                    $poPlaceholders[] = 'NOW()';
                }
                $poSql = 'INSERT INTO purchase_orders (' . implode(',', $poQuoted) . ') VALUES (' . implode(',', $poPlaceholders) . ')';
                $poTypes = '';
                $poVals = [];
                foreach ($poData as $v) {
                    $poTypes .= is_int($v) ? 'i' : (is_float($v) ? 'd' : 's');
                    $poVals[] = $v;
                }
                $poStmt = $conn->prepare($poSql);
                dist_mobile_bind($poStmt, $poTypes, $poVals);
                $poStmt->execute();
                $poId = (int) $conn->insert_id;
                $poStmt->close();

                if ($poId > 0 && dist_mobile_table_exists($conn, 'purchase_order_items')) {
                    $poiStmt = $conn->prepare(
                        'INSERT INTO purchase_order_items (po_id, product_id, product_name, quantity, unit_price, total_price, created_at)
                         VALUES (?, ?, ?, ?, ?, ?, NOW())'
                    );
                    foreach ($normalized as $it) {
                        $poiStmt->bind_param(
                            'iisidd',
                            $poId,
                            $it['product_id'],
                            $it['product_name'],
                            $it['quantity'],
                            $it['unit_price'],
                            $it['line_total']
                        );
                        $poiStmt->execute();
                    }
                    $poiStmt->close();
                }

                if ($poId > 0 && dist_mobile_table_exists($conn, 'notifications')) {
                    $msg = 'New Voice Order #' . $poNumber . ' booked by ' . $salesmanName . ' for ' . $retailerName . ' (₹' . number_format($totalAmount, 2) . ').';
                    $nStmt = $conn->prepare("INSERT INTO notifications (user_id, type, message, related_id, is_read, created_at) VALUES (?, 'distributor', ?, ?, 0, NOW())");
                    $nStmt->bind_param('isi', $distributorUserId, $msg, $poId);
                    $nStmt->execute();
                    $nStmt->close();
                }
            }

            $conn->commit();
        } catch (\Throwable $txErr) {
            try {
                $conn->rollback();
            } catch (\Throwable $rb) {
            }
            throw $txErr;
        }

        ok([
            'order_id' => $orderId,
            'order_number' => $poNumber,
            'retailer_id' => $retailerId,
            'retailer_name' => $retailerName,
            'total_amount' => $totalAmount,
            'items_count' => count($normalized),
            'payment_method' => $paymentMethod,
            'order_status' => $invoiceStatus,
            'message' => 'Voice order placed successfully.',
        ], 'Voice order placed successfully.');
    }

    // ── DEFAULT GET: CONTEXT & STATUS ──────────────────────
    if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'GET') {
        $retailers = $loadRetailers();
        $catalog = $loadCatalog($retailerIdParam);
        ok([
            'salesman_id' => $salesmanId,
            'salesman_name' => $salesmanName,
            'retailers' => $retailers,
            'payment_methods' => $paymentMethods,
            'available_products_count' => count($catalog),
            'supported_actions' => ['process_audio', 'process_text', 'preview', 'search_products', 'confirm'],
        ], 'Salesman voice order module active and ready.');
    }

    fail('Unknown or missing voice order action. Supported actions: process_audio, process_text, preview, search_products, confirm.', 422);
} catch (InvalidArgumentException $e) {
    fail($e->getMessage(), 422);
} catch (\Throwable $e) {
    error_log('[Salesman Voice Order API Error] ' . $e->getMessage() . ' @ ' . $e->getFile() . ':' . $e->getLine());
    fail($e->getMessage() ?: 'The voice order could not be processed. Please try again.', 500);
}
