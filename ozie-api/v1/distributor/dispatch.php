<?php
/** Distributor dispatch API. Mirrors dispatch-orders.php list and dispatch_submit flow. */
if (!defined('OZIE_API')) fail('Direct access is not permitted.', 403);
require_once __DIR__ . '/../../core/distributor_fulfillment_helpers.php';
[$db, $user, $userId, $distributorId] = ozie_dist_ful_context();
$method = strtoupper((string)($_SERVER['REQUEST_METHOD'] ?? 'GET'));
$scope = ozie_dist_ful_scope_sql('ro');
$scopeParams = ozie_dist_ful_scope_params($distributorId, $userId);

if ($method === 'GET') {
    $orderId = max(0, (int)($_GET['order_id'] ?? $_GET['id'] ?? 0));
    $limit = min(100, max(1, (int)($_GET['limit'] ?? 20)));
    $page = max(1, (int)($_GET['page'] ?? 1));
    $offset = ($page - 1) * $limit;
    $status = strtolower(trim((string)($_GET['status'] ?? 'pending')));
    $search = trim((string)($_GET['search'] ?? ''));
    if (!in_array($status, ['pending', 'dispatched', 'all'], true)) {
        fail('Invalid dispatch status filter.', 422, ['status' => 'Use pending, dispatched or all.']);
    }

    $where = " WHERE LOWER(COALESCE(ro.invoice_status,'')) = 'approved'
        AND LOWER(COALESCE(i.payment_status,'')) = 'paid'
        AND {$scope}";
    $params = $scopeParams;
    if ($status === 'pending') $where .= " AND (ro.dispatch_status IS NULL OR LOWER(ro.dispatch_status) IN ('', 'pending'))";
    elseif ($status === 'dispatched') $where .= " AND LOWER(COALESCE(ro.dispatch_status,'')) = 'dispatched'";
    if ($search !== '') {
        $where .= " AND (ro.invoice_number LIKE ? OR ro.shipping_name LIKE ? OR ro.shipping_city LIKE ? OR ro.bill_city LIKE ? OR EXISTS (SELECT 1 FROM retailer r_s WHERE r_s.user_id = ro.user_id AND (r_s.shop_name LIKE ? OR r_s.name LIKE ? OR r_s.city LIKE ?)))";
        $needle = '%' . $search . '%';
        array_push($params, $needle, $needle, $needle, $needle, $needle, $needle, $needle);
    }

    try {
        if ($orderId > 0) {
            $detailParams = $scopeParams;
            $detailParams[] = $orderId;
            $detailSql = ozie_dist_ful_order_select_sql() . $where . ' AND ro.id = ? LIMIT 1';
            $detail = ozie_dist_ful_one($db, $detailSql, $detailParams);
            if (!$detail) fail('Paid, approved dispatch order was not found for this distributor.', 404);
            ok(['order' => ozie_dist_ful_order_payload($db, $detail, true)], 'Dispatch order details loaded successfully.');
        }

        $fromSql = ' FROM retailer_orders ro LEFT JOIN invoices i ON i.id = (SELECT MAX(i2.id) FROM invoices i2 WHERE i2.order_id = ro.id)';
        $countRows = ozie_dist_ful_rows($db, 'SELECT COUNT(*) AS total' . $fromSql . $where, $params);
        $total = (int)($countRows[0]['total'] ?? 0);
        $listParams = $params;
        $listParams[] = $limit;
        $listParams[] = $offset;
        $rows = ozie_dist_ful_rows(
            $db,
            ozie_dist_ful_order_select_sql() . $where . ' ORDER BY ro.created_at DESC, ro.id DESC LIMIT ? OFFSET ?',
            $listParams
        );
        $orders = [];
        foreach ($rows as $row) $orders[] = ozie_dist_ful_order_payload($db, $row, false);
        ok([
            'orders' => $orders,
            'filters' => ['status' => $status, 'payment_status' => 'Paid', 'invoice_status' => 'Approved'],
            'pagination' => ['page' => $page, 'limit' => $limit, 'total' => $total, 'total_pages' => (int)ceil($total / max(1, $limit)), 'has_more' => ($offset + count($orders)) < $total],
        ], 'Distributor dispatch orders loaded successfully.');
    } catch (Throwable $e) {
        error_log('[ozie-api distributor dispatch GET] ' . get_class($e) . ': ' . $e->getMessage());
        fail('Unable to load dispatch orders. Please try again.', 500);
    }
}

if ($method !== 'POST') {
    header('Allow: GET, POST');
    fail('Method not allowed.', 405);
}

// Supports JSON and multipart/form-data. multipart is used when a manual invoice PDF is uploaded.
$body = array_merge(is_array($_POST) ? $_POST : [], json_body());
$orderId = (int)($body['order_id'] ?? $body['id'] ?? 0);
$warehouse = trim((string)($body['warehouse'] ?? ''));
$carrier = trim((string)($body['carrier'] ?? ''));
$tracking = strtoupper(trim((string)($body['tracking_no'] ?? $body['tracking'] ?? '')));
$etaRaw = trim((string)($body['eta'] ?? ''));
$invoiceVerified = in_array(strtolower((string)($body['invoice_verified'] ?? '')), ['1', 'yes', 'true'], true);
if ($orderId <= 0) fail('A valid order_id is required.', 422, ['order_id' => 'Required.']);
$validation = [];
if ($warehouse === '' || strlen($warehouse) > 100) $validation['warehouse'] = 'Warehouse is required (max 100 characters).';
if ($carrier === '' || strlen($carrier) > 100) $validation['carrier'] = 'Carrier is required (max 100 characters).';
if ($tracking === '' || strlen($tracking) > 100) $validation['tracking_no'] = 'Tracking number is required (max 100 characters).';
$eta = null;
if ($etaRaw !== '') {
    try { $eta = (new DateTime($etaRaw))->format('Y-m-d H:i:s'); }
    catch (Throwable $e) { $validation['eta'] = 'Enter a valid ETA date/time.'; }
} else {
    $validation['eta'] = 'ETA is required.';
}
if ($validation) fail('Please correct the dispatch details.', 422, $validation);

$manual = $_FILES['manual_invoice'] ?? null;
$manualProvided = is_array($manual) && (int)($manual['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_NO_FILE;
if ($manualProvided) {
    if ((int)($manual['error'] ?? UPLOAD_ERR_OK) !== UPLOAD_ERR_OK) fail('Manual invoice upload failed.', 422);
    if ((int)($manual['size'] ?? 0) <= 0 || (int)$manual['size'] > 10 * 1024 * 1024) fail('Invoice PDF must be between 1 byte and 10 MB.', 422);
    $tmp = (string)($manual['tmp_name'] ?? '');
    if ($tmp === '' || !is_uploaded_file($tmp)) fail('Invalid invoice upload.', 422);
    $finfo = function_exists('finfo_open') ? finfo_open(FILEINFO_MIME_TYPE) : false;
    $mime = $finfo ? finfo_file($finfo, $tmp) : '';
    if ($finfo) finfo_close($finfo);
    if ($mime !== 'application/pdf' || !str_starts_with((string)file_get_contents($tmp, false, null, 0, 5), '%PDF-')) {
        fail('Only a valid PDF invoice file is accepted.', 422);
    }
}

$uploadedPath = null;
try {
    $db->begin_transaction();
    $selectSql = ozie_dist_ful_order_select_sql() . ' WHERE ' . $scope . ' AND ro.id = ? FOR UPDATE';
    $lockParams = $scopeParams;
    $lockParams[] = $orderId;
    $order = ozie_dist_ful_one($db, $selectSql, $lockParams);
    if (!$order) throw new DomainException('Order was not found or does not belong to this distributor.', 404);
    if (strtolower((string)$order['invoice_status']) !== 'approved') throw new DomainException('Only approved orders can be dispatched.', 409);
    if (strtolower((string)($order['invoice_payment_status'] ?? '')) !== 'paid') throw new DomainException('Only fully paid invoices can be dispatched.', 409);
    if (!in_array(strtolower((string)($order['dispatch_status'] ?? 'pending')), ['', 'pending'], true)) {
        throw new DomainException('This order has already been dispatched.', 409);
    }

    $invoiceFile = '';
    if ($manualProvided) {
        $root = trim((string)($_SERVER['DOCUMENT_ROOT'] ?? ''));
        if ($root === '') $root = dirname(__DIR__, 3);
        $uploadDir = rtrim($root, DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR . 'uploads' . DIRECTORY_SEPARATOR . 'invoices';
        if (!is_dir($uploadDir) && !@mkdir($uploadDir, 0755, true) && !is_dir($uploadDir)) {
            throw new RuntimeException('Invoice upload directory is unavailable.');
        }
        if (!is_writable($uploadDir)) throw new RuntimeException('Invoice upload directory is not writable.');
        $invoiceFile = 'DISPATCH_INV_' . $orderId . '_' . bin2hex(random_bytes(6)) . '.pdf';
        $destination = $uploadDir . DIRECTORY_SEPARATOR . $invoiceFile;
        if (!move_uploaded_file((string)$manual['tmp_name'], $destination)) throw new RuntimeException('Unable to save the uploaded invoice PDF.');
        $uploadedPath = $destination;
    } else {
        if (!$invoiceVerified) throw new DomainException('Verify the existing invoice PDF or upload a manual invoice PDF before dispatch.', 422);
        if (!ozie_dist_ful_pdf_file_exists($order['pdf_path'] ?? null)) {
            throw new DomainException('The saved invoice PDF is not available on the server. Upload a manual invoice PDF.', 422);
        }
        $invoiceFile = basename((string)$order['pdf_path']);
    }

    $update = $db->prepare("UPDATE retailer_orders SET dispatch_status = 'Dispatched', warehouse = ?, carrier = ?, tracking_no = ?, eta = ?, dispatched_at = NOW(), invoice_file = ? WHERE id = ? AND (dispatch_status IS NULL OR dispatch_status = '' OR LOWER(dispatch_status) = 'pending')");
    $update->bind_param('sssssi', $warehouse, $carrier, $tracking, $eta, $invoiceFile, $orderId);
    $update->execute();
    if ($update->affected_rows !== 1) {
        $update->close();
        throw new DomainException('Order dispatch status changed. Refresh the order and try again.', 409);
    }
    $update->close();

    $notificationMessage = 'Your Order #' . ((string)($order['invoice_number'] ?: $order['order_number'] ?: $orderId)) . ' has been dispatched.';
    $notificationCreated = false;
    $hasPushSent = false;
    try {
        $colRes = $db->query("SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'notifications' AND COLUMN_NAME = 'push_sent' LIMIT 1");
        $hasPushSent = $colRes && $colRes->num_rows > 0;
        if ($colRes) $colRes->free();
    } catch (Throwable $ignored) {}
    $pushHelperFile = __DIR__ . '/../../core/push_helper.php';
    $canPushNow = is_file($pushHelperFile);
    if ($canPushNow) {
        require_once $pushHelperFile;
        $canPushNow = function_exists('push_key_path') && function_exists('send_push') && push_key_path() !== null;
    }
    $notifySql = $hasPushSent
        ? "INSERT INTO notifications (user_id, type, message, related_id, push_sent) VALUES (?, 'retailer', ?, ?, " . ($canPushNow ? '1' : '0') . ")"
        : "INSERT INTO notifications (user_id, type, message, related_id) VALUES (?, 'retailer', ?, ?)";
    $notify = $db->prepare($notifySql);
    $retailerUserId = (int)$order['user_id'];
    $notify->bind_param('isi', $retailerUserId, $notificationMessage, $orderId);
    $notify->execute();
    $notificationCreated = $notify->affected_rows === 1;
    $notifyId = (int)$db->insert_id;
    $notify->close();

    $db->commit();
    if ($canPushNow && $notificationCreated && $retailerUserId > 0) {
        send_push($db, $retailerUserId, 'Order Dispatched', $notificationMessage, [
            'notification_id' => $notifyId,
            'related_id' => $orderId,
        ]);
    }
    ok([
        'order_id' => $orderId,
        'invoice_number' => $order['invoice_number'] ?? $order['order_number'] ?? null,
        'dispatch_status' => 'Dispatched',
        'warehouse' => $warehouse,
        'carrier' => $carrier,
        'tracking_no' => $tracking,
        'eta' => $eta,
        'dispatched_at' => date('Y-m-d H:i:s'),
        'invoice_file' => $invoiceFile,
        'notification_created' => $notificationCreated,
        'whatsapp_notification' => 'Not sent by this API. Configure a server-side WhatsApp provider separately; website source contains a page-level credential and it is not copied into the API.',
    ], 'Order marked as dispatched successfully.');
} catch (DomainException $e) {
    try { $db->rollback(); } catch (Throwable $ignored) {}
    if ($uploadedPath && is_file($uploadedPath)) @unlink($uploadedPath);
    fail($e->getMessage(), $e->getCode() >= 400 && $e->getCode() <= 499 ? $e->getCode() : 422);
} catch (Throwable $e) {
    try { $db->rollback(); } catch (Throwable $ignored) {}
    if ($uploadedPath && is_file($uploadedPath)) @unlink($uploadedPath);
    error_log('[ozie-api distributor dispatch POST] ' . get_class($e) . ': ' . $e->getMessage());
    fail('Unable to dispatch this order. Please try again.', 500);
}
