<?php
require_once __DIR__ . '/../../core/distributor_mobile_helpers.php';
$ctx = dist_mobile_context();
$db = $ctx['db'];
$distId = (int)$ctx['distributor_id'];
$distributorSalesmanId = (int)($ctx['profile']['salesman_id'] ?? 0);
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

$assignedCondition = '1=1'; // admin-salesman.php lists the complete salesman table for distributor sessions.

if ($method === 'GET') {
    $salesmanId = max(0, (int)($_GET['salesman_id'] ?? $_GET['id'] ?? 0));
    $search = trim((string)($_GET['search'] ?? ''));
    $status = strtolower(trim((string)($_GET['status'] ?? '')));
    $page = max(1, (int)($_GET['page'] ?? 1));
    $limit = min(100, max(1, (int)($_GET['limit'] ?? 15)));
    $offset = ($page - 1) * $limit;

    $where = [$assignedCondition];
    $types = '';
    $params = [];
    if ($salesmanId > 0) { $where[] = 's.id = ?'; $types .= 'i'; $params[] = $salesmanId; }
    if ($search !== '') {
        $where[] = '(s.name LIKE ? OR s.email LIKE ? OR s.mobile LIKE ? OR CAST(s.id AS CHAR) LIKE ?)';
        $like = '%' . $search . '%'; $types .= 'ssss'; array_push($params, $like, $like, $like, $like);
    }
    if (in_array($status, ['active','inactive'], true)) { $where[] = 'LOWER(COALESCE(s.status,\'\')) = ?'; $types .= 's'; $params[] = $status; }
    $whereSql = implode(' AND ', $where);

    $count = $db->prepare("SELECT COUNT(DISTINCT s.id) AS total FROM salesman s WHERE {$whereSql}");
    $countParams = $params; dist_mobile_bind($count, $types, $countParams); $count->execute();
    $total = (int)($count->get_result()->fetch_assoc()['total'] ?? 0); $count->close();

    $loginExpr = (dist_mobile_table_exists($db, 'login_history') && dist_mobile_column_exists($db, 'login_history', 'user_id'))
        ? 'EXISTS(SELECT 1 FROM login_history lh WHERE lh.user_id=s.user_id)' : '0';
    $retailerCountExpr = "(SELECT COUNT(*) FROM retailer r WHERE r.salesman_id=s.id AND r.distributor_id={$distId})";
    $visitExpr = (dist_mobile_table_exists($db, 'salesman_visits') && dist_mobile_column_exists($db, 'salesman_visits', 'salesman_id'))
        ? '(SELECT COUNT(*) FROM salesman_visits sv WHERE sv.salesman_id=s.id AND DATE(sv.visit_date)=CURDATE())' : '0';
    $collectionExpr = (dist_mobile_table_exists($db, 'salesman_visits') && dist_mobile_column_exists($db, 'salesman_visits', 'amount') && dist_mobile_column_exists($db, 'salesman_visits', 'visit_purpose'))
        ? "(SELECT COALESCE(SUM(sv.amount),0) FROM salesman_visits sv WHERE sv.salesman_id=s.id AND sv.visit_purpose='collection' AND DATE(sv.visit_date)=CURDATE())" : '0';

    $sql = "SELECT s.id,s.user_id,s.name,s.email,s.mobile,s.address,s.state,s.city,s.status,s.photo,
                   {$loginExpr} AS has_logged_in, {$retailerCountExpr} AS assigned_retailers,
                   {$visitExpr} AS today_visits, {$collectionExpr} AS today_collections
            FROM salesman s WHERE {$whereSql} ORDER BY s.id DESC LIMIT ? OFFSET ?";
    $stmt = $db->prepare($sql);
    $listParams = array_merge($params, [$limit, $offset]);
    $listTypes = $types . 'ii';
    dist_mobile_bind($stmt, $listTypes, $listParams);
    $stmt->execute(); $res = $stmt->get_result(); $items = [];
    while ($r = $res->fetch_assoc()) {
        foreach (['id','user_id','assigned_retailers','today_visits'] as $k) $r[$k] = (int)($r[$k] ?? 0);
        $r['today_collections'] = (float)($r['today_collections'] ?? 0);
        $r['has_logged_in'] = (bool)$r['has_logged_in'];
        $r['photo_url'] = !empty($r['photo']) ? dist_mobile_public_url('uploads/' . $r['photo']) : null;
        $r['mobile_masked'] = (string)($r['mobile'] ?? '');
        $r['permissions'] = ['can_view'=>true,'can_create'=>false,'can_update'=>true,'can_delete'=>false];
        $items[] = $r;
    }
    $stmt->close();

    if ($salesmanId > 0) {
        if (!$items) fail('Salesman not found in this distributor team.', 404);
        ok(['salesman'=>$items[0]], 'Salesman details loaded successfully.');
    }
    $activeCount = 0;
    foreach ($items as $item) if (strtolower((string)$item['status']) === 'active') $activeCount++;
    // Whole-team totals (ignore search/status filter) for the 3 stat cards.
    $teamRes = $db->query("SELECT COUNT(*) AS all_total, COALESCE(SUM(LOWER(TRIM(COALESCE(status,'')))='active'),0) AS active_total FROM salesman s WHERE {$assignedCondition}");
    $teamRow = $teamRes ? $teamRes->fetch_assoc() : [];
    $teamAll = (int)($teamRow['all_total'] ?? 0);
    $teamActive = (int)($teamRow['active_total'] ?? 0);
    ok([
        'summary'=>[
            'total'=>$total,
            'all_total'=>$teamAll,
            'active'=>$teamActive,
            'inactive'=>max(0,$teamAll-$teamActive),
            'active_on_page'=>$activeCount,
            'inactive_on_page'=>max(0,count($items)-$activeCount)
        ],
        'salesmen'=>$items,
        'permissions'=>['can_view'=>true,'can_create'=>false,'can_update'=>true,'can_delete'=>false],
        'pagination'=>['page'=>$page,'limit'=>$limit,'total'=>$total,'total_pages'=>(int)ceil($total/max(1,$limit))]
    ], 'Salesmen loaded successfully.');
}

if ($method === 'POST') {
    $input = dist_mobile_input();
    $action = strtolower(dist_mobile_str($input, 'action', 'update'));
    if (!in_array($action, ['update','edit','update_salesman'], true)) {
        fail('Distributor website allows salesman update only; create and delete are disabled.', 403);
    }
    $salesmanId = max(0, (int)($input['salesman_id'] ?? $input['id'] ?? 0));
    if ($salesmanId < 1) fail('Valid salesman_id is required.', 422);
    $verify = $db->prepare('SELECT s.id,s.user_id,s.mobile FROM salesman s WHERE s.id=? LIMIT 1');
    $verify->bind_param('i', $salesmanId); $verify->execute();
    $current = $verify->get_result()->fetch_assoc(); $verify->close();
    if (!$current) fail('Salesman not found in this distributor team.', 404);

    $name = dist_mobile_str($input, 'name');
    $email = strtolower(dist_mobile_str($input, 'email'));
    $address = dist_mobile_str($input, 'address');
    $city = dist_mobile_str($input, 'city');
    $state = dist_mobile_str($input, 'state');
    $status = strtolower(dist_mobile_str($input, 'status', 'active'));
    $newPassword = dist_mobile_str($input, 'password');
    if ($name === '') fail('name is required.', 422);
    if ($email !== '' && !filter_var($email, FILTER_VALIDATE_EMAIL)) fail('Enter a valid email address.', 422);
    if (!in_array($status, ['active','inactive'], true)) fail('status must be active or inactive.', 422);
    if ($newPassword !== '' && strlen($newPassword) < 6) fail('Password must contain at least 6 characters.', 422);

    $hash = $newPassword !== '' ? password_hash($newPassword, PASSWORD_DEFAULT) : null;
    $photoFile = null;
    if (!empty($_FILES['filstor']['name'])) $photoFile = dist_mobile_upload('filstor', 'salesman', ['image/jpeg'=>'jpg','image/png'=>'png','image/webp'=>'webp'], 5242880);
    elseif (!empty($_FILES['photo']['name'])) $photoFile = dist_mobile_upload('photo', 'salesman', ['image/jpeg'=>'jpg','image/png'=>'png','image/webp'=>'webp'], 5242880);
    $db->begin_transaction();
    try {
        $u = $db->prepare('UPDATE users SET name=?,email=?,password=COALESCE(?,password) WHERE id=?');
        $u->bind_param('sssi', $name, $email, $hash, $current['user_id']); $u->execute(); $u->close();
        if ($hash !== null && $photoFile !== null) {
            $s = $db->prepare('UPDATE salesman SET name=?,email=?,address=?,city=?,state=?,status=?,password=?,photo=? WHERE id=?');
            $s->bind_param('ssssssssi', $name, $email, $address, $city, $state, $status, $hash, $photoFile, $salesmanId);
        } elseif ($hash !== null) {
            $s = $db->prepare('UPDATE salesman SET name=?,email=?,address=?,city=?,state=?,status=?,password=? WHERE id=?');
            $s->bind_param('sssssssi', $name, $email, $address, $city, $state, $status, $hash, $salesmanId);
        } elseif ($photoFile !== null) {
            $s = $db->prepare('UPDATE salesman SET name=?,email=?,address=?,city=?,state=?,status=?,photo=? WHERE id=?');
            $s->bind_param('sssssssi', $name, $email, $address, $city, $state, $status, $photoFile, $salesmanId);
        } else {
            $s = $db->prepare('UPDATE salesman SET name=?,email=?,address=?,city=?,state=?,status=? WHERE id=?');
            $s->bind_param('ssssssi', $name, $email, $address, $city, $state, $status, $salesmanId);
        }
        $s->execute(); $s->close();
        $db->commit();
    } catch (Throwable $e) {
        $db->rollback(); error_log('[ozie-api distributor salesmen] '.$e->getMessage());
        fail('Unable to update salesman. Please check server logs.', 500);
    }
    ok(['salesman_id'=>$salesmanId,'user_id'=>(int)$current['user_id'],'name'=>$name,'email'=>$email,'mobile'=>$current['mobile'],'status'=>$status], 'Salesman updated successfully.');
}

fail('Method not allowed.', 405);    