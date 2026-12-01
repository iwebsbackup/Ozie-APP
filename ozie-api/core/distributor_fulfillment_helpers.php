<?php
/**
 * Shared distributor order/dispatch access helpers.
 * Ownership is resolved from retailer.distributor_id, active
 * retailer_distributor_mapping rows, or the historical purchase_orders record.
 */
if (!defined('OZIE_API')) fail('Direct access is not permitted.', 403);

function ozie_dist_ful_context(): array
{
    $user = require_auth();
    $userId = (int)($user['id'] ?? 0);
    $userType = strtolower(trim((string)($user['user_type'] ?? '')));
    if ($userId <= 0) fail('Invalid authenticated user.', 401);
    if ($userType !== '' && $userType !== 'distributor') {
        fail('This endpoint is available to distributor accounts only.', 403);
    }

    $db = db();
    $stmt = $db->prepare('SELECT id, user_id, name, status FROM distributor WHERE user_id = ? LIMIT 1');
    $stmt->bind_param('i', $userId);
    $stmt->execute();
    $dist = $stmt->get_result()->fetch_assoc();
    $stmt->close();
    if (!$dist) fail('Distributor profile was not found.', 404);
    if (strtolower((string)($dist['status'] ?? 'active')) !== 'active') {
        fail('This distributor account is inactive.', 403);
    }

    return [$db, $user, $userId, (int)$dist['id'], $dist];
}

function ozie_dist_ful_scope_sql(string $orderAlias = 'ro'): string
{
    // $orderAlias is supplied only by these API handlers (never user input).
    return "(
        EXISTS (
            SELECT 1 FROM retailer r_scope
            WHERE r_scope.user_id = {$orderAlias}.user_id
              AND (
                r_scope.distributor_id IN (?, ?)
                OR EXISTS (
                    SELECT 1 FROM retailer_distributor_mapping rdm_scope
                    WHERE (rdm_scope.retailer_id = r_scope.id OR rdm_scope.retailer_id = r_scope.user_id)
                      AND rdm_scope.distributor_id IN (?, ?)
                      AND LOWER(COALESCE(rdm_scope.status, 'active')) = 'active'
                )
              )
        )
        OR EXISTS (
            SELECT 1 FROM purchase_orders po_scope
            WHERE po_scope.order_id = {$orderAlias}.id
              AND po_scope.distributor_id IN (?, ?)
        )
    )";
}

function ozie_dist_ful_scope_params(int $distributorId, int $userId): array
{
    return [$distributorId, $userId, $distributorId, $userId, $distributorId, $userId];
}

function ozie_dist_ful_bind(mysqli_stmt $stmt, array &$values): void
{
    if (!$values) return;
    $types = '';
    foreach ($values as $value) {
        if (is_int($value)) $types .= 'i';
        elseif (is_float($value)) $types .= 'd';
        else $types .= 's';
    }
    $args = [&$types];
    foreach ($values as &$value) $args[] = &$value;
    unset($value);
    if (!call_user_func_array([$stmt, 'bind_param'], $args)) {
        throw new RuntimeException('Unable to bind distributor fulfillment query.');
    }
}

function ozie_dist_ful_rows(mysqli $db, string $sql, array $params = []): array
{
    $stmt = $db->prepare($sql);
    ozie_dist_ful_bind($stmt, $params);
    $stmt->execute();
    $result = $stmt->get_result();
    $rows = $result instanceof mysqli_result ? ($result->fetch_all(MYSQLI_ASSOC) ?: []) : [];
    if ($result instanceof mysqli_result) $result->free();
    $stmt->close();
    return $rows;
}

function ozie_dist_ful_one(mysqli $db, string $sql, array $params = []): ?array
{
    $rows = ozie_dist_ful_rows($db, $sql, $params);
    return $rows[0] ?? null;
}

function ozie_dist_ful_public_url(?string $path): ?string
{
    $path = trim((string)$path);
    if ($path === '') return null;
    if (preg_match('#^https?://#i', $path)) return $path;
    $base = rtrim((string)config('public_base_url', ''), '/');
    if ($base === '') {
        $host = (string)($_SERVER['HTTP_HOST'] ?? '');
        if ($host === '') return '/' . ltrim($path, '/');
        $base = 'https://' . $host;
    }
    return $base . '/' . ltrim($path, '/');
}

function ozie_dist_ful_get_items(mysqli $db, int $orderId): array
{
    $items = ozie_dist_ful_rows(
        $db,
        'SELECT id, product_id, product_name, product_price AS unit_price, product_quantity AS quantity, product_totalprice AS line_total, created_at FROM retailer_order_details WHERE order_id = ? ORDER BY id ASC',
        [$orderId]
    );
    if ($items) return $items;

    // Older orders may only have entries in the product sales ledger.
    $items = ozie_dist_ful_rows(
        $db,
        'SELECT id, sold_product_id AS product_id, sold_as_name AS product_name, unit_price, quantity_sold AS quantity, total_amount AS line_total, sale_date AS created_at FROM product_sales_ledger WHERE order_id = ? ORDER BY id ASC',
        [(string)$orderId]
    );
    if ($items) return $items;

    // Historical distributor-linked retailer orders may have PO items instead.
    $po = ozie_dist_ful_one($db, 'SELECT id FROM purchase_orders WHERE order_id = ? ORDER BY id DESC LIMIT 1', [$orderId]);
    if ($po) {
        return ozie_dist_ful_rows(
            $db,
            'SELECT id, product_id, product_name, unit_price, quantity, total_price AS line_total, created_at FROM purchase_order_items WHERE po_id = ? ORDER BY id ASC',
            [(int)$po['id']]
        );
    }
    return [];
}

function ozie_dist_ful_order_select_sql(): string
{
    return "SELECT
        ro.id, ro.user_id, ro.invoice_number AS order_number, ro.invoice_date,
        ro.invoice_status, ro.order_status, ro.payment_status AS order_payment_status,
        ro.payment_method AS order_payment_method, ro.total,
        ro.bill_address, ro.bill_city, ro.bill_state, ro.bill_pincode, ro.bill_contactnumber, ro.bill_gst,
        ro.shipping_name, ro.shipping_address, ro.shipping_city, ro.shipping_state, ro.shipping_pincode, ro.shipping_contact,
        ro.dispatch_status, ro.packing_status, ro.warehouse, ro.carrier, ro.tracking_no, ro.eta,
        ro.dispatched_at, ro.received_at, ro.invoice_file, ro.created_at,
        (SELECT COUNT(*) FROM retailer_order_details rod_count WHERE rod_count.order_id = ro.id) AS saved_detail_count,
        (SELECT COUNT(*) FROM product_sales_ledger ledger_count WHERE ledger_count.order_id = CAST(ro.id AS CHAR)) AS ledger_detail_count,
        (SELECT COUNT(*) FROM purchase_orders po_count JOIN purchase_order_items poi_count ON poi_count.po_id = po_count.id WHERE po_count.order_id = ro.id) AS po_item_count,
        COALESCE(NULLIF(i.invoice_number, ''), NULLIF(ro.invoice_number, '')) AS invoice_number,
        i.payment_status AS invoice_payment_status, i.payment_method AS invoice_payment_method,
        i.paid_amount, i.due_amount, i.due_date AS invoice_due_date, i.pdf_path,
        COALESCE(NULLIF(r.shop_name, ''), NULLIF(r.name, ''), NULLIF(u.name, ''), NULLIF(ro.shipping_name, ''), 'Retailer') AS retailer_name,
        r.mobile AS retailer_mobile, r.city AS retailer_city, r.state AS retailer_state,
        r.pincode AS retailer_pincode, r.gst AS retailer_gst
    FROM retailer_orders ro
    LEFT JOIN retailer r ON r.user_id = ro.user_id
    LEFT JOIN users u ON u.id = ro.user_id
    LEFT JOIN invoices i ON i.id = (
        SELECT MAX(i2.id) FROM invoices i2 WHERE i2.order_id = ro.id
    )";
}

function ozie_dist_ful_order_payload(mysqli $db, array $row, bool $withItems = true): array
{
    $orderId = (int)$row['id'];
    $items = $withItems ? ozie_dist_ful_get_items($db, $orderId) : [];
    $itemsCount = $withItems ? count($items) : max((int)($row['saved_detail_count'] ?? 0), (int)($row['ledger_detail_count'] ?? 0), (int)($row['po_item_count'] ?? 0));
    $invoicePdf = !empty($row['pdf_path']) ? (string)$row['pdf_path'] : null;
    $dispatchInvoice = !empty($row['invoice_file']) ? 'uploads/invoices/' . basename((string)$row['invoice_file']) : null;
    $pdfUrl = ozie_dist_ful_public_url($invoicePdf ?: $dispatchInvoice);
    return [
        'id' => $orderId,
        'order_id' => $orderId,
        'order_number' => $row['order_number'] ?? null,
        'invoice_number' => $row['invoice_number'] ?? null,
        'invoice_status' => $row['invoice_status'] ?? null,
        'order_status' => $row['order_status'] ?? null,
        'retailer' => [
            'user_id' => (int)$row['user_id'],
            'name' => $row['retailer_name'] ?? 'Retailer',
            'mobile' => $row['retailer_mobile'] ?? null,
            'city' => $row['retailer_city'] ?? $row['shipping_city'] ?? null,
            'state' => $row['retailer_state'] ?? $row['shipping_state'] ?? null,
            'pincode' => $row['retailer_pincode'] ?? $row['shipping_pincode'] ?? null,
            'gst' => $row['retailer_gst'] ?? $row['bill_gst'] ?? null,
        ],
        'total' => (float)$row['total'],
        'payment' => [
            'status' => $row['invoice_payment_status'] ?? $row['order_payment_status'] ?? null,
            'method' => $row['invoice_payment_method'] ?? $row['order_payment_method'] ?? null,
            'paid_amount' => $row['paid_amount'] !== null ? (float)$row['paid_amount'] : null,
            'due_amount' => $row['due_amount'] !== null ? (float)$row['due_amount'] : null,
            'due_date' => $row['invoice_due_date'] ?? null,
        ],
        'billing' => [
            'address' => $row['bill_address'] ?? null,
            'city' => $row['bill_city'] ?? null,
            'state' => $row['bill_state'] ?? null,
            'pincode' => $row['bill_pincode'] ?? null,
            'contact' => $row['bill_contactnumber'] ?? null,
            'gst' => $row['bill_gst'] ?? null,
        ],
        'shipping' => [
            'name' => $row['shipping_name'] ?? null,
            'address' => $row['shipping_address'] ?? null,
            'city' => $row['shipping_city'] ?? null,
            'state' => $row['shipping_state'] ?? null,
            'pincode' => $row['shipping_pincode'] ?? null,
            'contact' => $row['shipping_contact'] ?? null,
        ],
        'dispatch' => [
            'status' => $row['dispatch_status'] ?? 'Pending',
            'packing_status' => $row['packing_status'] ?? 'Pending',
            'warehouse' => $row['warehouse'] ?? null,
            'carrier' => $row['carrier'] ?? null,
            'tracking_number' => $row['tracking_no'] ?? null,
            'eta' => $row['eta'] ?? null,
            'dispatched_at' => $row['dispatched_at'] ?? null,
            'received_at' => $row['received_at'] ?? null,
        ],
        'invoice' => [
            'available' => $pdfUrl !== null,
            'pdf_url' => $pdfUrl,
            'file' => $row['invoice_file'] ?? null,
        ],
        'items_count' => $itemsCount,
        'items' => $withItems ? $items : null,
        'created_at' => $row['created_at'] ?? null,
    ];
}

function ozie_dist_ful_pdf_file_exists(?string $storedPath): bool
{
    $storedPath = trim((string)$storedPath);
    if ($storedPath === '' || preg_match('#^https?://#i', $storedPath)) return false;
    if (strpos($storedPath, '..') !== false) return false;
    $root = trim((string)($_SERVER['DOCUMENT_ROOT'] ?? ''));
    if ($root === '') $root = dirname(__DIR__, 2);
    $candidate = rtrim($root, DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR . ltrim($storedPath, '/\\');
    $realRoot = realpath($root);
    $realFile = realpath($candidate);
    return $realRoot !== false && $realFile !== false && is_file($realFile)
        && strpos($realFile, $realRoot . DIRECTORY_SEPARATOR) === 0;
}
