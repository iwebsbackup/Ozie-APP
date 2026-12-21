<?php
require_once __DIR__ . '/../../core/distributor_mobile_helpers.php';
$ctx = dist_mobile_context();
$db = $ctx['db'];
$distId = (int)$ctx['distributor_id'];
$userId = (int)$ctx['user_id'];
$profileSalesmanId = (int)($ctx['profile']['salesman_id'] ?? 0);
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'GET') fail('Method not allowed. Retailer Form History is read-only.', 405);
if (!dist_mobile_table_exists($db, 'vendor_data_sheet')) fail('Retailer form history table (vendor_data_sheet) is not available.', 503);

$hasVdsSalesmanId = dist_mobile_column_exists($db, 'vendor_data_sheet', 'salesman_id');
$hasVdsDistCol = dist_mobile_column_exists($db, 'vendor_data_sheet', 'distributor_id');
$hasRetailerSalesman = dist_mobile_table_exists($db, 'retailer')
    && dist_mobile_column_exists($db, 'retailer', 'salesman_id');
$hasSalesmanTable = dist_mobile_table_exists($db, 'salesman');
$hasSalesmanUserId = $hasSalesmanTable && dist_mobile_column_exists($db, 'salesman', 'user_id');
$hasSalesmanName = $hasSalesmanTable && dist_mobile_column_exists($db, 'salesman', 'name');

// Collect salesmen assigned to this distributor when scoping columns exist.
$salesmanIds = [];
if ($profileSalesmanId > 0) $salesmanIds[$profileSalesmanId] = $profileSalesmanId;
if ($hasRetailerSalesman) {
    $retScope = dist_mobile_retailer_scope('r');
    foreach ([$distId, $userId] as $scopeId) {
        if ($scopeId <= 0) continue;
        $st = $db->prepare("SELECT DISTINCT r.salesman_id FROM retailer r WHERE {$retScope} AND r.salesman_id>0");
        $p = [$scopeId, $scopeId];
        dist_mobile_bind($st, 'ii', $p);
        $st->execute();
        $rs = $st->get_result();
        while ($r = $rs->fetch_assoc()) {
            $id = (int)$r['salesman_id'];
            if ($id > 0) $salesmanIds[$id] = $id;
        }
        $st->close();
    }
}
if ($hasSalesmanTable && dist_mobile_column_exists($db, 'salesman', 'distributor_id')) {
    $cols = $hasSalesmanUserId ? 'id, user_id' : 'id';
    $st = $db->prepare("SELECT {$cols} FROM salesman WHERE distributor_id IN (?, ?)");
    $st->bind_param('ii', $distId, $userId);
    $st->execute();
    $rs = $st->get_result();
    while ($r = $rs->fetch_assoc()) {
        $id = (int)$r['id'];
        if ($id > 0) $salesmanIds[$id] = $id;
        if ($hasSalesmanUserId) {
            $suid = (int)($r['user_id'] ?? 0);
            if ($suid > 0) $salesmanIds[$suid] = $suid;
        }
    }
    $st->close();
}
$salesmanIds = array_values($salesmanIds);

$page = max(1, (int)($_GET['page'] ?? 1));
$limit = min(100, max(1, (int)($_GET['limit'] ?? 15)));
$offset = ($page - 1) * $limit;
$search = trim((string)($_GET['search'] ?? ''));
$formId = max(0, (int)($_GET['form_id'] ?? $_GET['id'] ?? 0));

$scopeOr = [];
$scopeTypes = '';
$scopeParams = [];
if ($salesmanIds && $hasVdsSalesmanId) {
    $placeholders = implode(',', array_fill(0, count($salesmanIds), '?'));
    $scopeOr[] = "v.salesman_id IN ({$placeholders})";
    $scopeTypes .= str_repeat('i', count($salesmanIds));
    array_push($scopeParams, ...$salesmanIds);
}
if ($hasVdsDistCol) {
    $scopeOr[] = 'v.distributor_id IN (?, ?)';
    $scopeTypes .= 'ii';
    array_push($scopeParams, $distId, $userId);
}

$where = [];
$types = '';
$params = [];
if ($scopeOr) {
    $where[] = '(' . implode(' OR ', $scopeOr) . ')';
    $types .= $scopeTypes;
    array_push($params, ...$scopeParams);
} else {
    $where[] = '1=0';
}

if ($search !== '') {
    $searchCols = [];
    foreach (['shop_name', 'license_vendor_name', 'license_retailer_name', 'contact_number', 'city', 'state'] as $col) {
        if (dist_mobile_column_exists($db, 'vendor_data_sheet', $col)) {
            $searchCols[] = "v.{$col} LIKE ?";
        }
    }
    if ($searchCols) {
        $where[] = '(' . implode(' OR ', $searchCols) . ')';
        $like = '%' . $search . '%';
        $types .= str_repeat('s', count($searchCols));
        for ($i = 0; $i < count($searchCols); $i++) {
            $params[] = $like;
        }
    }
}
if ($formId > 0) {
    $where[] = 'v.id=?';
    $types .= 'i';
    $params[] = $formId;
}
$whereSql = $where ? implode(' AND ', $where) : '1=1';

$salesmanSelect = '';
if ($hasSalesmanName && $hasVdsSalesmanId) {
    $match = $hasSalesmanUserId ? '(s.id = v.salesman_id OR s.user_id = v.salesman_id)' : 's.id = v.salesman_id';
    $salesmanSelect = ", (SELECT s.name FROM salesman s WHERE {$match} LIMIT 1) AS _joined_salesman_name";
}

$orderParts = [];
foreach (['created_at', 'submitted_at', 'date_created'] as $dtCol) {
    if (dist_mobile_column_exists($db, 'vendor_data_sheet', $dtCol)) {
        $orderParts[] = "v.{$dtCol} DESC";
        break;
    }
}
$orderParts[] = 'v.id DESC';
$orderSql = implode(', ', $orderParts);

function dist_form_photo_url(string $raw): ?string
{
    $raw = trim($raw);
    if ($raw === '') return null;
    if (preg_match('#^https?://#i', $raw)) return $raw;
    $rel = ltrim(str_replace('\\', '/', $raw), '/');
    return dist_mobile_public_url(str_starts_with($rel, 'uploads/') ? $rel : 'uploads/retailers/' . $rel);
}

function dist_form_add_urls(array $row): array
{
    $joinedSalesman = trim((string)($row['_joined_salesman_name'] ?? ''));
    unset($row['_joined_salesman_name']);
    if (trim((string)($row['salesman_name'] ?? '')) === '' && $joinedSalesman !== '') {
        $row['salesman_name'] = $joinedSalesman;
    }
    if (trim((string)($row['license_vendor_name'] ?? '')) === '' && !empty($row['license_retailer_name'])) {
        $row['license_vendor_name'] = (string)$row['license_retailer_name'];
    }
    if (trim((string)($row['created_at'] ?? '')) === '') {
        foreach (['submitted_at', 'date_created'] as $k) {
            if (!empty($row[$k])) {
                $row['created_at'] = (string)$row[$k];
                break;
            }
        }
    }

    $license = trim((string)($row['license_photo'] ?? ''));
    $row['license_photo_url'] = $license !== '' ? dist_form_photo_url($license) : null;

    $photos = $row['shop_photos'] ?? '';
    if (is_array($photos)) {
        $decoded = $photos;
    } else {
        $rawPhotos = trim((string)$photos);
        $decoded = json_decode($rawPhotos, true);
        if (!is_array($decoded) && $rawPhotos !== '') {
            $decoded = explode(',', $rawPhotos);
        }
    }
    $urls = [];
    if (is_array($decoded)) {
        foreach ($decoded as $photo) {
            $u = dist_form_photo_url((string)$photo);
            if ($u !== null) $urls[] = $u;
        }
    }
    $row['shop_photo_urls'] = $urls;
    $row['id'] = (int)($row['id'] ?? 0);
    $row['salesman_id'] = (int)($row['salesman_id'] ?? 0);
    return $row;
}

if ($formId > 0) {
    $st = $db->prepare("SELECT v.*{$salesmanSelect} FROM vendor_data_sheet v WHERE {$whereSql} LIMIT 1");
    $p = $params;
    dist_mobile_bind($st, $types, $p);
    $st->execute();
    $row = $st->get_result()->fetch_assoc();
    $st->close();
    if (!$row) fail('Retailer form not found for this distributor.', 404);
    ok(['form' => dist_form_add_urls($row)], 'Retailer form details loaded successfully.');
}

$count = $db->prepare("SELECT COUNT(*) AS total FROM vendor_data_sheet v WHERE {$whereSql}");
$p = $params;
dist_mobile_bind($count, $types, $p);
$count->execute();
$total = (int)($count->get_result()->fetch_assoc()['total'] ?? 0);
$count->close();

$st = $db->prepare("SELECT v.*{$salesmanSelect} FROM vendor_data_sheet v WHERE {$whereSql} ORDER BY {$orderSql} LIMIT ? OFFSET ?");
$p = $params;
$t = $types . 'ii';
$p[] = $limit;
$p[] = $offset;
dist_mobile_bind($st, $t, $p);
$st->execute();
$rs = $st->get_result();
$forms = [];
while ($row = $rs->fetch_assoc()) $forms[] = dist_form_add_urls($row);
$st->close();

ok([
    'summary' => ['total' => $total],
    'forms' => $forms,
    'retailer_forms' => $forms,
    'pagination' => [
        'page' => $page,
        'limit' => $limit,
        'total' => $total,
        'total_pages' => (int)ceil($total / max(1, $limit)),
    ],
], 'Retailer form history loaded successfully.');
