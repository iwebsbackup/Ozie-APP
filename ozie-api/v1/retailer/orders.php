<?php
/**
 * Ozie API — Retailer Approved Orders (View Orders)
 * Endpoint: GET /v1/retailer/orders
 */

if (!defined('OZIE_API')) {
    http_response_code(403);
    header('Content-Type: application/json; charset=utf-8');
    header('X-Content-Type-Options: nosniff');
    echo '{"success":false,"message":"Direct access is not permitted.","data":null,"errors":null}';
    exit;
}

// ── 0. Response Compatibility Helper ───────────────────────
if (!function_exists('success')) {
    function success($data = [], $message = 'Success', $code = 200) {
        if (function_exists('ok')) {
            ok($data, $message, $code);
        } else {
            http_response_code($code);
            header('Content-Type: application/json; charset=utf-8');
            echo json_encode([
                'success' => true,
                'message' => $message,
                'data'    => $data,
                'errors'  => null
            ], JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
            exit;
        }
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
if (!$db && isset($GLOBALS['con'])) {
    $db = $GLOBALS['con'];
}
if (!$db) {
    $siteRootDb = dirname(__DIR__, 3) . '/db.php';
    if (file_exists($siteRootDb)) {
        @include_once $siteRootDb;
        $db = $conn ?? ($con ?? null);
    }
}

// ── 2. Universal Bulletproof Query Helpers ─────────────────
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
                    if (is_int($val) || is_float($val)) {
                        $rep = (string)$val;
                    } elseif (is_null($val)) {
                        $rep = "NULL";
                    } else {
                        $rep = "'" . mysqli_real_escape_string($db, (string)$val) . "'";
                    }
                    $pos = strpos($escapedSql, '?');
                    if ($pos !== false) {
                        $escapedSql = substr_replace($escapedSql, $rep, $pos, 1);
                    }
                }
                $res = $db->query($escapedSql);
                return ($res instanceof mysqli_result) ? ($res->fetch_all(MYSQLI_ASSOC) ?: []) : [];
            }
        } catch (\Throwable $e) {
            error_log("[Orders Query Error] " . $e->getMessage() . " | SQL: " . $sql);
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

// ── 3. Safe Date Formatter ─────────────────────────────────
$safeDate = function ($dateStr, $format = 'd M Y, h:i A'): ?string {
    if (!$dateStr || $dateStr === '0000-00-00' || $dateStr === '0000-00-00 00:00:00') {
        return null;
    }
    $ts = strtotime((string)$dateStr);
    return ($ts !== false && $ts > 0) ? date($format, $ts) : null;
};

// ── 4. Authentication & Role Handling ─────────────────────
$invoiceLinksFile = dirname(__DIR__, 2) . '/core/invoice_links.php';
if (!is_file($invoiceLinksFile)) {
    error_log('[ozie-api] Missing invoice-link helper: ' . $invoiceLinksFile);
    fail('Invoice link service is not installed.', 500);
}
require_once $invoiceLinksFile;

$user = require_auth();
if (is_object($user)) {
    $user = (array)$user;
}

$user_id = (int)($user['id'] ?? $user['user_id'] ?? $user['uid'] ?? 0);
if ($user_id <= 0) {
    fail('Invalid authenticated user identifier.', 401);
}

$user_type = strtolower(trim($user['user_type'] ?? $user['role'] ?? $user['type'] ?? 'retailer'));

if ($user_type !== 'salesman' && $user_type !== 'retailer') {
    $checkRet = safe_one($db, "SELECT id, user_id FROM retailer WHERE user_id = ? OR id = ? LIMIT 1", [$user_id, $user_id]);
    if (!empty($checkRet)) {
        $user_type = 'retailer';
        if (!empty($checkRet['user_id'])) {
            $user_id = (int)$checkRet['user_id'];
        }
    }
}

// ── 5. Build Filters & Dynamic WHERE Clause ───────────────
$where_clauses = [];
$params = [];

if ($user_type === 'salesman') {
    $where_clauses[] = "salesman_id = ?";
    $params[] = $user_id;
} else {
    $where_clauses[] = "user_id = ?";
    $params[] = $user_id;
}

$where_clauses[] = "invoice_status = 'Approved'";

// Search Filter
$search = trim($_GET['search'] ?? ($_GET['term'] ?? ($_GET['q'] ?? '')));
if ($search !== '') {
    $where_clauses[] = "(invoice_number LIKE ? OR shipping_name LIKE ?)";
    $params[] = "%$search%";
    $params[] = "%$search%";
}

// Date Range Filters
$start_date = trim($_GET['start_date'] ?? '');
$end_date   = trim($_GET['end_date'] ?? '');

if ($start_date !== '') {
    $where_clauses[] = "DATE(created_at) >= ?";
    $params[] = $start_date;
}
if ($end_date !== '') {
    $where_clauses[] = "DATE(created_at) <= ?";
    $params[] = $end_date;
}

$where_sql = implode(' AND ', $where_clauses);
$has_active_filters = (!empty($search) || !empty($start_date) || !empty($end_date));

// ── 6. Summary & Count Totals Query ───────────────────────
$summarySql = "SELECT COUNT(*) as total_items, COALESCE(SUM(total), 0) as total_amount FROM retailer_orders WHERE $where_sql";
$summaryRow = safe_one($db, $summarySql, $params) ?: [];

$total_items  = (int)($summaryRow['total_items'] ?? 0);
$total_amount = (float)($summaryRow['total_amount'] ?? 0.0);

// ── 7. Pagination Logic ────────────────────────────────────
$limit = isset($_GET['limit']) && is_numeric($_GET['limit']) ? min(100, max(1, (int)$_GET['limit'])) : 15;
$page  = isset($_GET['page']) && is_numeric($_GET['page']) ? max(1, (int)$_GET['page']) : 1;
$offset = ($page - 1) * $limit;
$total_pages = $total_items > 0 ? (int)ceil($total_items / $limit) : 1;

// ── 8. Fetch Paginated Orders ──────────────────────────────
$ordersSql = "SELECT * FROM retailer_orders WHERE $where_sql ORDER BY created_at DESC LIMIT $offset, $limit";
$ordersList = safe_query($db, $ordersSql, $params);

// Resolve the site base URL once for product media and stored invoice PDFs.
$protocol = (!empty($_SERVER['HTTPS']) && strtolower((string)$_SERVER['HTTPS']) !== 'off')
    || strtolower((string)($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '')) === 'https'
    ? 'https://' : 'http://';
$httpHost = trim((string)($_SERVER['HTTP_HOST'] ?? ''));
if ($httpHost === '' || !preg_match('/^[a-z0-9.-]+(?::[0-9]{1,5})?$/i', $httpHost)) {
    $httpHost = 'demo.orderezee.com';
}
$siteBaseUrl = $protocol . $httpHost . '/';

$toMediaUrl = function ($path) use ($siteBaseUrl): ?string {
    $path = trim((string)$path);
    if ($path === '') return null;
    if (preg_match('#^https?://#i', $path)) return $path;
    return $siteBaseUrl . ltrim($path, '/');
};

$orders = [];
$orderIds = [];
foreach ($ordersList as $row) {
    $oid = (int)($row['id'] ?? 0);
    if ($oid > 0) $orderIds[] = $oid;
}
$orderIds = array_values(array_unique($orderIds));

// Load the retailer profiles used as fallback only when the historical order snapshot
// does not contain an address/contact value. Keep the source marker in the response.
$orderUserIds = [];
foreach ($ordersList as $row) {
    $rowUserId = (int)($row['user_id'] ?? 0);
    if ($rowUserId > 0) $orderUserIds[] = $rowUserId;
}
$orderUserIds = array_values(array_unique($orderUserIds));
$retailerProfilesByUser = [];
$retailerProfilesById = [];
if (!empty($orderUserIds)) {
    $profilePlaceholders = implode(',', array_fill(0, count($orderUserIds), '?'));
    $profileRows = safe_query(
        $db,
        "SELECT id, user_id, name, shop_name, address, city, state, pincode, mobile, gst
         FROM retailer
         WHERE user_id IN ($profilePlaceholders) OR id IN ($profilePlaceholders)",
        array_merge($orderUserIds, $orderUserIds)
    );
    foreach ($profileRows as $profileRow) {
        $profileUserId = (int)($profileRow['user_id'] ?? 0);
        $profileId = (int)($profileRow['id'] ?? 0);
        if ($profileUserId > 0) $retailerProfilesByUser[$profileUserId] = $profileRow;
        if ($profileId > 0) $retailerProfilesById[$profileId] = $profileRow;
    }
}

// Product metadata is deliberately loaded separately. A missing optional products
// column must never make the base order-item query fail and return an empty items array.
$productMetaById = [];
$itemsByOrder = [];
$makeOrderItem = function (array $itemRow, string $source) use (&$productMetaById, $toMediaUrl): array {
    $productId = (int)($itemRow['product_id'] ?? 0);
    $meta = $productMetaById[$productId] ?? [];
    $photo = trim((string)($itemRow['photo'] ?? $meta['photo'] ?? ''));
    $photoPath = $photo;
    if ($photoPath !== '' && !preg_match('#^https?://#i', $photoPath) && stripos($photoPath, 'uploads/') !== 0) {
        $photoPath = 'uploads/' . ltrim($photoPath, '/');
    }
    $name = trim((string)($itemRow['product_name'] ?? ''));
    if ($name === '') $name = trim((string)($meta['catalog_product_name'] ?? ''));
    $quantity = (int)($itemRow['quantity'] ?? 0);
    $unitPrice = (float)($itemRow['unit_price'] ?? 0);
    $lineTotal = (float)($itemRow['line_total'] ?? 0);
    return [
        'id'                  => (int)($itemRow['item_id'] ?? 0),
        'detail_id'           => (int)($itemRow['item_id'] ?? 0),
        'product_id'          => $productId,
        'product_name'        => $name,
        'name'                => $name,
        'brand'               => $itemRow['brand'] ?? ($meta['brand'] ?? null),
        'sku'                 => $itemRow['sku'] ?? ($meta['meta_retailer_id'] ?? null),
        'manufacturer_code'   => $itemRow['manufacturer_code'] ?? ($meta['manufacturer_code'] ?? null),
        'category_id'         => isset($itemRow['category_id']) ? (int)$itemRow['category_id'] : (isset($meta['category_id']) ? (int)$meta['category_id'] : null),
        'category'            => $itemRow['category'] ?? ($meta['category'] ?? null),
        'photo'               => $photo !== '' ? $photo : null,
        'photo_url'           => $toMediaUrl($photoPath),
        'unit_size'           => $itemRow['unit_size'] ?? ($meta['unit_size'] ?? null),
        'units'               => isset($itemRow['units']) ? (int)$itemRow['units'] : (isset($meta['units']) ? (int)$meta['units'] : null),
        'packing_type'        => $itemRow['packing_type'] ?? ($meta['packing_type'] ?? null),
        'product_description' => $itemRow['product_description'] ?? ($meta['product_description'] ?? null),
        'quantity'             => $quantity,
        'product_quantity'    => $quantity,
        'unit_price'           => $unitPrice,
        'product_price'       => $unitPrice,
        'line_total'           => $lineTotal,
        'product_totalprice'  => $lineTotal,
        'created_at'           => $itemRow['item_created_at'] ?? null,
        'items_source'         => $source
    ];
};

if (!empty($orderIds)) {
    $idPlaceholders = implode(',', array_fill(0, count($orderIds), '?'));

    // Source 1 (canonical): retailer_order_details. Query only guaranteed order-line
    // columns; no product JOIN here so optional product metadata cannot hide line items.
    $detailRows = safe_query(
        $db,
        "SELECT id AS item_id, order_id, product_id, product_name,
                product_price AS unit_price, product_quantity AS quantity,
                product_totalprice AS line_total, created_at AS item_created_at
         FROM retailer_order_details
         WHERE order_id IN ($idPlaceholders)
         ORDER BY order_id ASC, id ASC",
        $orderIds
    );
    $productIds = [];
    foreach ($detailRows as $itemRow) {
        $productId = (int)($itemRow['product_id'] ?? 0);
        if ($productId > 0) $productIds[] = $productId;
    }
    foreach ($detailRows as $itemRow) {
        $itemOrderId = (int)($itemRow['order_id'] ?? 0);
        $itemsByOrder[$itemOrderId][] = $makeOrderItem($itemRow, 'retailer_order_details');
    }

    // Source 2: distributor PO lines for orders created by older Credit/COD API builds.
    $poItemRows = safe_query(
        $db,
        "SELECT po.order_id, poi.id AS item_id, poi.product_id, poi.product_name,
                poi.unit_price, poi.quantity, poi.total_price AS line_total,
                poi.created_at AS item_created_at
         FROM purchase_orders po
         INNER JOIN purchase_order_items poi ON poi.po_id = po.id
         WHERE po.order_id IN ($idPlaceholders)
         ORDER BY po.order_id ASC, poi.id ASC",
        $orderIds
    );
    foreach ($poItemRows as $itemRow) {
        $productId = (int)($itemRow['product_id'] ?? 0);
        if ($productId > 0) $productIds[] = $productId;
        $itemOrderId = (int)($itemRow['order_id'] ?? 0);
        if (empty($itemsByOrder[$itemOrderId])) {
            $itemsByOrder[$itemOrderId][] = $makeOrderItem($itemRow, 'purchase_order_items');
        }
    }

    // Source 3: product_sales_ledger is populated by the mobile/API checkout and can
    // recover line items from older orders where the detail/PO rows were not persisted.
    // Older scripts may store either the numeric retailer_orders.id or the business
    // invoice number in this varchar column, so resolve both reference formats.
    $orderReferenceToId = [];
    $ledgerLookupKeys = array_map('strval', $orderIds);
    foreach ($ordersList as $orderRowForLedger) {
        $ledgerOrderId = (int)($orderRowForLedger['id'] ?? 0);
        $ledgerInvoiceNumber = trim((string)($orderRowForLedger['invoice_number'] ?? ''));
        if ($ledgerOrderId > 0) $orderReferenceToId[(string)$ledgerOrderId] = $ledgerOrderId;
        if ($ledgerInvoiceNumber !== '' && $ledgerOrderId > 0) {
            $orderReferenceToId[$ledgerInvoiceNumber] = $ledgerOrderId;
            $ledgerLookupKeys[] = $ledgerInvoiceNumber;
        }
    }
    $ledgerLookupKeys = array_values(array_unique(array_filter($ledgerLookupKeys, static function ($v) { return (string)$v !== ''; })));
    if (!empty($ledgerLookupKeys)) {
        $ledgerPlaceholders = implode(',', array_fill(0, count($ledgerLookupKeys), '?'));
        $ledgerRows = safe_query(
            $db,
            "SELECT order_id AS order_reference, id AS item_id,
                    sold_product_id AS product_id, sold_as_name AS product_name,
                    unit_price, quantity_sold AS quantity, total_amount AS line_total,
                    sale_date AS item_created_at
             FROM product_sales_ledger
             WHERE order_id IN ($ledgerPlaceholders)
             ORDER BY id ASC",
            $ledgerLookupKeys
        );
        foreach ($ledgerRows as $itemRow) {
            $productId = (int)($itemRow['product_id'] ?? 0);
            if ($productId > 0) $productIds[] = $productId;
            $orderReference = trim((string)($itemRow['order_reference'] ?? ''));
            $itemOrderId = (int)($orderReferenceToId[$orderReference] ?? 0);
            if ($itemOrderId > 0 && empty($itemsByOrder[$itemOrderId])) {
                $itemsByOrder[$itemOrderId][] = $makeOrderItem($itemRow, 'product_sales_ledger');
            }
        }
    }

    // Enrich all recovered product lines in one optional query. If it fails, the saved
    // product name/price/quantity/line total still remain available in the response.
    $productIds = array_values(array_unique(array_filter($productIds)));
    if (!empty($productIds)) {
        $productPlaceholders = implode(',', array_fill(0, count($productIds), '?'));
        $productRows = safe_query(
            $db,
            "SELECT id, name AS catalog_product_name, brand, meta_retailer_id,
                    manufacturer_code, category_id, category, photo, units,
                    packing_type, unit_size, details AS product_description
             FROM products WHERE id IN ($productPlaceholders)",
            $productIds
        );
        foreach ($productRows as $productRow) {
            $productMetaById[(int)$productRow['id']] = $productRow;
        }

        // Rebuild items after optional metadata is loaded so product thumbnails/brand/SKU
        // are populated without repeating the order-line database query.
        foreach ($itemsByOrder as $itemOrderId => $items) {
            foreach ($items as $index => $item) {
                $meta = $productMetaById[(int)($item['product_id'] ?? 0)] ?? [];
                foreach (['brand', 'sku', 'manufacturer_code', 'category_id', 'category', 'photo', 'unit_size', 'units', 'packing_type', 'product_description'] as $field) {
                    if (($item[$field] ?? null) === null || ($item[$field] ?? '') === '') {
                        $metaField = $field === 'sku' ? 'meta_retailer_id' : ($field === 'photo' ? 'photo' : $field);
                        if (array_key_exists($metaField, $meta)) $itemsByOrder[$itemOrderId][$index][$field] = $meta[$metaField];
                    }
                }
                $photo = trim((string)($itemsByOrder[$itemOrderId][$index]['photo'] ?? ''));
                $photoPath = $photo;
                if ($photoPath !== '' && !preg_match('#^https?://#i', $photoPath) && stripos($photoPath, 'uploads/') !== 0) {
                    $photoPath = 'uploads/' . ltrim($photoPath, '/');
                }
                $itemsByOrder[$itemOrderId][$index]['photo_url'] = $toMediaUrl($photoPath);
                if (empty($itemsByOrder[$itemOrderId][$index]['product_name']) && !empty($meta['catalog_product_name'])) {
                    $itemsByOrder[$itemOrderId][$index]['product_name'] = $meta['catalog_product_name'];
                    $itemsByOrder[$itemOrderId][$index]['name'] = $meta['catalog_product_name'];
                }
            }
        }
    }
}

foreach ($ordersList as $row) {
    $oid            = (int)$row['id'];
    $payment_status = $row['payment_status'] ?? 'Pending';
    $invoice_num    = !empty($row['invoice_number']) ? $row['invoice_number'] : ('ORD-' . $oid);
    $shipping_name  = !empty($row['shipping_name']) ? trim($row['shipping_name']) : 'N/A';
    $orderItems     = $itemsByOrder[$oid] ?? [];
    $itemCount      = count($orderItems);
    $itemQuantity   = 0;
    $itemSubtotal   = 0.0;
    foreach ($orderItems as $orderItem) {
        $itemQuantity += (int)($orderItem['quantity'] ?? 0);
        $itemSubtotal += (float)($orderItem['line_total'] ?? 0);
    }

    if (strtolower((string)$payment_status) === 'paid') {
        $payment_badge = 'Paid';
        $payment_color = 'success';
    } elseif (in_array(strtolower((string)$payment_status), ['partially paid', 'partial paid'], true)) {
        $payment_badge = 'Partial';
        $payment_color = 'primary';
    } else {
        $payment_badge = 'Pending';
        $payment_color = 'warning';
    }

    $retailerProfile = $retailerProfilesByUser[(int)($row['user_id'] ?? 0)]
        ?? $retailerProfilesById[(int)($row['user_id'] ?? 0)]
        ?? [];

    $invoiceNumberFromOrder = ozie_normalize_invoice_number((string)($row['invoice_number'] ?? ''));
    $invoiceRecord = safe_one(
        $db,
        'SELECT id, invoice_number, invoice_date, payment_status, payment_method, subtotal, special_discounts_applied, due_date, paid_amount, due_amount, pdf_path, created_at, retailer_id, salesman_id, payment_done_by FROM invoices WHERE order_id = ? ORDER BY id DESC LIMIT 1',
        [$oid]
    );

    // Legacy invoices can be linked by business invoice number even if an older workflow
    // stored a different/empty order_id in invoices. Scope this fallback to this retailer.
    if ((!$invoiceRecord || empty($invoiceRecord['invoice_number'])) && $invoiceNumberFromOrder !== '') {
        $profileRetailerId = (int)($retailerProfile['id'] ?? 0);
        $invoiceRetailerIds = array_values(array_unique(array_filter([$profileRetailerId, (int)($row['user_id'] ?? 0)])));
        if (!empty($invoiceRetailerIds)) {
            $invoiceRetailerPlaceholders = implode(',', array_fill(0, count($invoiceRetailerIds), '?'));
            $invoiceRecord = safe_one(
                $db,
                "SELECT id, invoice_number, invoice_date, payment_status, payment_method, subtotal, special_discounts_applied, due_date, paid_amount, due_amount, pdf_path, created_at, retailer_id, salesman_id, payment_done_by
                 FROM invoices
                 WHERE invoice_number = ? AND retailer_id IN ($invoiceRetailerPlaceholders)
                 ORDER BY id DESC LIMIT 1",
                array_merge([$invoiceNumberFromOrder], $invoiceRetailerIds)
            );
        }
    }

    $invoiceRecordNumber = trim((string)($invoiceRecord['invoice_number'] ?? ''));
    $invoiceNumber = ozie_normalize_invoice_number($invoiceRecordNumber !== '' ? $invoiceRecordNumber : $invoiceNumberFromOrder);
    $purchaseOrder = safe_one(
        $db,
        'SELECT id, po_number, distributor_id, total_amount, payment_method, payment_status, po_status, po_date, approved_by, approved_at, remarks, created_at, updated_at FROM purchase_orders WHERE order_id = ? ORDER BY id DESC LIMIT 1',
        [$oid]
    );
    $invoiceViewUrl = ($invoiceRecord && $invoiceNumber !== '') ? ozie_invoice_signed_view_url($invoiceNumber) : null;
    $invoicePdfPath = trim((string)($invoiceRecord['pdf_path'] ?? '')) !== ''
        ? $invoiceRecord['pdf_path']
        : ($row['invoice_file'] ?? null);
    $invoicePdfUrl  = $toMediaUrl($invoicePdfPath);

    $specialDiscountsRaw = $invoiceRecord['special_discounts_applied'] ?? null;
    $specialDiscounts = null;
    if (is_string($specialDiscountsRaw) && trim($specialDiscountsRaw) !== '') {
        $decodedDiscounts = json_decode($specialDiscountsRaw, true);
        $specialDiscounts = (json_last_error() === JSON_ERROR_NONE) ? $decodedDiscounts : $specialDiscountsRaw;
    }

    // Prefer the address captured on the order. If an older order did not snapshot it,
    // fall back to the retailer's current profile and label that source explicitly.
    $firstValue = static function (...$values) {
        foreach ($values as $value) {
            if ($value !== null && trim((string)$value) !== '') return $value;
        }
        return null;
    };
    $shippingSource = (!empty($row['shipping_address']) && !empty($row['shipping_city']) && !empty($row['shipping_state']))
        ? 'retailer_orders' : 'retailer_orders_with_profile_fallbacks';
    $billingSource = (!empty($row['bill_address']) && !empty($row['bill_city']) && !empty($row['bill_state']))
        ? 'retailer_orders' : 'retailer_orders_with_profile_fallbacks';
    $shippingDetails = [
        'name'    => $firstValue($row['shipping_name'] ?? null, $retailerProfile['name'] ?? null, $shipping_name),
        'address' => $firstValue($row['shipping_address'] ?? null, $retailerProfile['address'] ?? null, $row['bill_address'] ?? null),
        'city'    => $firstValue($row['shipping_city'] ?? null, $retailerProfile['city'] ?? null, $row['bill_city'] ?? null),
        'state'   => $firstValue($row['shipping_state'] ?? null, $retailerProfile['state'] ?? null, $row['bill_state'] ?? null),
        'pincode' => $firstValue($row['shipping_pincode'] ?? null, $retailerProfile['pincode'] ?? null, $row['bill_pincode'] ?? null),
        'contact' => $firstValue($row['shipping_contact'] ?? null, $row['bill_contactnumber'] ?? null, $retailerProfile['mobile'] ?? null),
        'source'  => $shippingSource
    ];
    $billingDetails = [
        'address' => $firstValue($row['bill_address'] ?? null, $retailerProfile['address'] ?? null),
        'city'    => $firstValue($row['bill_city'] ?? null, $retailerProfile['city'] ?? null),
        'state'   => $firstValue($row['bill_state'] ?? null, $retailerProfile['state'] ?? null),
        'pincode' => $firstValue($row['bill_pincode'] ?? null, $retailerProfile['pincode'] ?? null),
        'contact' => $firstValue($row['bill_contactnumber'] ?? null, $retailerProfile['mobile'] ?? null),
        'gst'     => $firstValue($row['bill_gst'] ?? null, $retailerProfile['gst'] ?? null),
        'source'  => $billingSource
    ];

    $resolvedPaymentMethod = $firstValue($row['payment_method'] ?? null, $invoiceRecord['payment_method'] ?? null);
    $resolvedPaymentStatus = $firstValue($row['payment_status'] ?? null, $invoiceRecord['payment_status'] ?? null, 'Pending');
    if (strtolower((string)$resolvedPaymentStatus) === 'paid') {
        $payment_badge = 'Paid';
        $payment_color = 'success';
    } elseif (in_array(strtolower((string)$resolvedPaymentStatus), ['partially paid', 'partial paid'], true)) {
        $payment_badge = 'Partial';
        $payment_color = 'primary';
    } else {
        $payment_badge = 'Pending';
        $payment_color = 'warning';
    }
    $orderTotal = (float)($row['total'] ?? 0);
    $invoicePaidAmount = isset($invoiceRecord['paid_amount']) ? (float)$invoiceRecord['paid_amount'] : null;
    $invoiceDueAmount = isset($invoiceRecord['due_amount']) ? (float)$invoiceRecord['due_amount'] : null;
    if ($invoicePaidAmount === null || ($invoicePaidAmount <= 0 && strtolower((string)$resolvedPaymentStatus) === 'paid')) {
        $invoicePaidAmount = strtolower((string)$resolvedPaymentStatus) === 'paid' ? $orderTotal : 0.0;
    }
    if ($invoiceDueAmount === null || ($invoiceDueAmount <= 0 && strtolower((string)$resolvedPaymentStatus) !== 'paid' && $orderTotal > $invoicePaidAmount)) {
        $invoiceDueAmount = max(0, $orderTotal - $invoicePaidAmount);
    }

    $paymentDetails = [
        'method'        => $resolvedPaymentMethod,
        'status'        => $resolvedPaymentStatus,
        'badge'         => $payment_badge,
        'color'         => $payment_color,
        'payment_date'  => $firstValue($row['payment_date'] ?? null),
        'due_date'      => $firstValue($row['due_date'] ?? null, $invoiceRecord['due_date'] ?? null),
        'paid_amount'   => $invoicePaidAmount,
        'due_amount'    => $invoiceDueAmount,
        'payment_done_by' => $firstValue($row['payment_done_by'] ?? null, $invoiceRecord['payment_done_by'] ?? null)
    ];
    $logisticsDetails = [
        'packing_status' => $row['packing_status'] ?? 'Pending',
        'dispatch_status'=> $row['dispatch_status'] ?? 'Pending',
        'warehouse'      => $row['warehouse'] ?? null,
        'carrier'        => $row['carrier'] ?? null,
        'tracking_number'=> $row['tracking_no'] ?? null,
        'eta'            => $row['eta'] ?? null,
        'dispatched_at'  => $row['dispatched_at'] ?? null,
        'received_at'    => $row['received_at'] ?? null
    ];
    $knownSubtotal = isset($invoiceRecord['subtotal']) && $invoiceRecord['subtotal'] !== null && (float)$invoiceRecord['subtotal'] > 0
        ? (float)$invoiceRecord['subtotal']
        : ($itemCount > 0 ? $itemSubtotal : $orderTotal);
    $pricingDetails = [
        'items_subtotal' => round($itemCount > 0 ? $itemSubtotal : $knownSubtotal, 2),
        'items_subtotal_source' => $itemCount > 0 ? 'order_items' : (((float)($invoiceRecord['subtotal'] ?? 0) > 0) ? 'invoices.subtotal' : 'retailer_orders.total_fallback'),
        'order_total'    => $orderTotal,
        'coupon_code'    => $row['coupon_code'] ?? null,
        'coupon_discount'=> (float)($row['coupon_discount'] ?? 0),
        'total_quantity' => $itemQuantity,
        'item_count'     => $itemCount
    ];
    $invoiceDetails = [
        'invoice_number' => $invoiceNumber !== '' ? $invoiceNumber : null,
        'invoice_record_found' => (bool)$invoiceRecord,
        'invoice_warning' => ($invoiceNumber !== '' && !$invoiceRecord) ? 'Invoice number is saved on retailer_orders, but no matching invoices table record was found. The invoice link cannot be confirmed.' : null,
        'invoice_date'   => $firstValue($invoiceRecord['invoice_date'] ?? null, $row['invoice_date'] ?? null, $row['created_at'] ?? null),
        'invoice_status' => $row['invoice_status'] ?? null,
        'payment_status' => $firstValue($invoiceRecord['payment_status'] ?? null, $resolvedPaymentStatus),
        'payment_method' => $firstValue($invoiceRecord['payment_method'] ?? null, $resolvedPaymentMethod),
        'subtotal'       => round($knownSubtotal, 2),
        'paid_amount'    => $invoicePaidAmount,
        'due_amount'     => $invoiceDueAmount,
        'due_date'       => $firstValue($invoiceRecord['due_date'] ?? null, $row['due_date'] ?? null),
        'special_discounts' => $specialDiscounts,
        'pdf_url'        => $invoicePdfUrl,
        'view_url'       => $invoiceViewUrl
    ];
    $purchaseOrderDetails = $purchaseOrder ? [
        'id'            => (int)($purchaseOrder['id'] ?? 0),
        'po_number'     => $purchaseOrder['po_number'] ?? null,
        'distributor_id'=> isset($purchaseOrder['distributor_id']) ? (int)$purchaseOrder['distributor_id'] : null,
        'total_amount'  => isset($purchaseOrder['total_amount']) ? (float)$purchaseOrder['total_amount'] : null,
        'payment_method'=> $purchaseOrder['payment_method'] ?? null,
        'payment_status'=> $purchaseOrder['payment_status'] ?? null,
        'status'        => $purchaseOrder['po_status'] ?? null,
        'po_date'       => $purchaseOrder['po_date'] ?? null,
        'approved_by'   => isset($purchaseOrder['approved_by']) ? (int)$purchaseOrder['approved_by'] : null,
        'approved_at'   => $purchaseOrder['approved_at'] ?? null,
        'remarks'       => $purchaseOrder['remarks'] ?? null,
        'created_at'    => $purchaseOrder['created_at'] ?? null,
        'updated_at'    => $purchaseOrder['updated_at'] ?? null
    ] : null;

    $orders[] = [
        'id'                      => $oid,
        'order_id'                => $oid,
        'order_number'            => $invoice_num,
        'po_number'               => $purchaseOrder['po_number'] ?? null,
        'purchase_order_status'   => $purchaseOrder['po_status'] ?? null,
        'invoice_number'          => $invoiceNumber !== '' ? $invoiceNumber : null,
        'invoice_record_found'    => (bool)$invoiceRecord,
        'invoice_available'       => (bool)$invoiceViewUrl,
        'invoice_view_url'        => $invoiceViewUrl,
        'invoice_pdf_url'         => $invoicePdfUrl,
        'invoice_link_api'        => '/ozie-api/index.php?route=v1/retailer/invoice-link&order_id=' . $oid,
        'invoice_link_expires_in_seconds' => $invoiceViewUrl ? 604800 : null,
        'shipping_name'           => $shippingDetails['name'] ?? $shipping_name,
        'total'                   => (float)($row['total'] ?? 0.0),
        'invoice_status'          => $row['invoice_status'] ?? 'Approved',
        'order_status'            => $row['order_status'] ?? null,
        'payment_status'          => $resolvedPaymentStatus,
        'payment_badge'           => $payment_badge,
        'payment_color'           => $payment_color,
        'created_at'              => $row['created_at'] ?? '',
        'formatted_date'          => $safeDate($row['created_at'] ?? null) ?? date('d M Y, h:i A'),
        // Flat convenience fields preserve compatibility with existing app screens.
        'shipping_address'        => $shippingDetails['address'] ?? null,
        'shipping_city'           => $shippingDetails['city'] ?? null,
        'shipping_state'          => $shippingDetails['state'] ?? null,
        'shipping_pincode'        => $shippingDetails['pincode'] ?? null,
        'shipping_contact'        => $shippingDetails['contact'] ?? null,
        'bill_address'            => $billingDetails['address'] ?? null,
        'bill_city'               => $billingDetails['city'] ?? null,
        'bill_state'              => $billingDetails['state'] ?? null,
        'bill_pincode'            => $billingDetails['pincode'] ?? null,
        'bill_contactnumber'      => $billingDetails['contact'] ?? null,
        'bill_gst'                => $billingDetails['gst'] ?? null,
        'payment_method'          => $resolvedPaymentMethod,
        'payment_date'            => $paymentDetails['payment_date'] ?? null,
        'due_date'                => $paymentDetails['due_date'] ?? null,
        'packing_status'          => $row['packing_status'] ?? 'Pending',
        'dispatch_status'         => $row['dispatch_status'] ?? 'Pending',
        'warehouse'               => $row['warehouse'] ?? null,
        'carrier'                 => $row['carrier'] ?? null,
        'tracking_no'             => $row['tracking_no'] ?? null,
        'eta'                     => $row['eta'] ?? null,
        'dispatched_at'           => $row['dispatched_at'] ?? null,
        'received_at'             => $row['received_at'] ?? null,
        'coupon_code'             => $row['coupon_code'] ?? null,
        'coupon_discount'         => (float)($row['coupon_discount'] ?? 0),
        'items_count'             => $itemCount,
        'items_available'         => ($itemCount > 0),
        'items_source'            => $orderItems[0]['items_source'] ?? null,
        'items_missing_reason'    => $itemCount > 0 ? null : 'No saved line items found in retailer_order_details, purchase_order_items, or product_sales_ledger. The order total is still available from retailer_orders.total; product names and quantities cannot be reconstructed from the total alone.',
        'order_value_source'      => 'retailer_orders.total',
        'total_quantity'          => $itemQuantity,
        'items_subtotal'          => round($itemCount > 0 ? $itemSubtotal : $knownSubtotal, 2),
        'items'                   => $orderItems,
        'order_items'             => $orderItems,
        'shipping_details'        => $shippingDetails,
        'billing_details'         => $billingDetails,
        'payment_details'         => $paymentDetails,
        'logistics_details'       => $logisticsDetails,
        'pricing'                 => $pricingDetails,
        'invoice_details'         => $invoiceDetails,
        'purchase_order'          => $purchaseOrderDetails,
        // Full detail object for apps that prefer one nested payload.
        'order_details'           => [
            'order'             => [
                'id'             => $oid,
                'order_number'   => $invoice_num,
                'order_status'   => $row['order_status'] ?? null,
                'invoice_status' => $row['invoice_status'] ?? 'Approved',
                'created_at'     => $row['created_at'] ?? null,
                'formatted_date' => $safeDate($row['created_at'] ?? null),
                'total'          => (float)($row['total'] ?? 0.0),
                'items_source'   => $orderItems[0]['items_source'] ?? null,
                'shipping_source'=> $shippingSource,
                'billing_source' => $billingSource
            ],
            'items'             => $orderItems,
            'shipping'          => $shippingDetails,
            'billing'           => $billingDetails,
            'payment'            => $paymentDetails,
            'logistics'          => $logisticsDetails,
            'pricing'            => $pricingDetails,
            'invoice'            => $invoiceDetails,
            'purchase_order'     => $purchaseOrderDetails
        ]
    ];
}

// ── 9. Return Unified JSON Response (Using native ok()) ───
ok([
    'summary' => [
        'total_orders' => $total_items,
        'total_amount' => $total_amount
    ],
    'filters' => [
        'search'             => $search,
        'start_date'         => $start_date,
        'end_date'           => $end_date,
        'has_active_filters' => $has_active_filters
    ],
    'pagination' => [
        'current_page'  => $page,
        'limit'         => $limit,
        'total_items'   => $total_items,
        'total_pages'   => $total_pages,
        'has_next_page' => ($page < $total_pages),
        'has_prev_page' => ($page > 1)
    ],
    'orders' => $orders
], 'Approved orders loaded successfully.');