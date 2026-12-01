<?php
/** Distributor approved retailer orders API. Mirrors approved-orders-list.php. */
if (!defined('OZIE_API')) fail('Direct access is not permitted.', 403);
require_once __DIR__ . '/../../core/distributor_fulfillment_helpers.php';
[$db, $user, $userId, $distributorId] = ozie_dist_ful_context();
if (strtoupper((string)($_SERVER['REQUEST_METHOD'] ?? 'GET')) !== 'GET') {
    header('Allow: GET');
    fail('Method not allowed.', 405);
}

$orderId = max(0, (int)($_GET['order_id'] ?? $_GET['id'] ?? 0));
$limit = min(100, max(1, (int)($_GET['limit'] ?? 20)));
$page = max(1, (int)($_GET['page'] ?? 1));
$offset = ($page - 1) * $limit;
$search = trim((string)($_GET['search'] ?? ''));
$status = strtolower(trim((string)($_GET['status'] ?? 'approved')));
$allowedStatuses = ['approved', 'all', 'pending', 'completed', 'rejected'];
if (!in_array($status, $allowedStatuses, true)) fail('Invalid status filter.', 422, ['status' => 'Use approved, pending, completed, rejected or all.']);

$scope = ozie_dist_ful_scope_sql('ro');
$where = ' WHERE ' . $scope;
$params = ozie_dist_ful_scope_params($distributorId, $userId);
if ($status === 'approved') {
    $where .= " AND LOWER(COALESCE(ro.invoice_status,'')) = 'approved'";
} elseif ($status !== 'all') {
    $where .= ' AND LOWER(COALESCE(ro.order_status, ro.invoice_status, \'pending\')) = ?';
    $params[] = $status;
}
if ($search !== '') {
    $where .= ' AND (ro.invoice_number LIKE ? OR CAST(ro.id AS CHAR) LIKE ? OR ro.shipping_name LIKE ? OR ro.shipping_city LIKE ?)';
    $needle = '%' . $search . '%';
    array_push($params, $needle, $needle, $needle, $needle);
}

try {
    $countRows = ozie_dist_ful_rows($db, 'SELECT COUNT(*) AS total FROM retailer_orders ro' . $where, $params);
    $total = (int)($countRows[0]['total'] ?? 0);

    $selectSql = ozie_dist_ful_order_select_sql() . $where . ' ORDER BY ro.created_at DESC, ro.id DESC LIMIT ? OFFSET ?';
    $listParams = $params;
    $listParams[] = $limit;
    $listParams[] = $offset;
    $rows = ozie_dist_ful_rows($db, $selectSql, $listParams);

    if ($orderId > 0) {
        $detailParams = ozie_dist_ful_scope_params($distributorId, $userId);
        $detailParams[] = $orderId;
        $detail = ozie_dist_ful_one(
            $db,
            ozie_dist_ful_order_select_sql() . ' WHERE ' . $scope . ' AND ro.id = ? LIMIT 1',
            $detailParams
        );
        if (!$detail) fail('Approved order was not found for this distributor.', 404);
        ok(['order' => ozie_dist_ful_order_payload($db, $detail, true)], 'Distributor order details loaded successfully.');
    }

    $orders = [];
    foreach ($rows as $row) $orders[] = ozie_dist_ful_order_payload($db, $row, false);
    ok([
        'orders' => $orders,
        'filters' => ['status' => $status, 'search' => $search !== '' ? $search : null],
        'pagination' => [
            'page' => $page,
            'limit' => $limit,
            'total' => $total,
            'total_pages' => (int)ceil($total / max(1, $limit)),
            'has_more' => ($offset + count($orders)) < $total,
        ],
    ], 'Distributor approved orders loaded successfully.');
} catch (Throwable $e) {
    error_log('[ozie-api distributor orders] ' . get_class($e) . ': ' . $e->getMessage());
    fail('Unable to load distributor orders. Please try again.', 500);
}
