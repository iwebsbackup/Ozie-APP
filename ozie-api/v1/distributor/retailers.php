<?php
require_once __DIR__ . '/../../core/distributor_mobile_helpers.php';
$ctx = dist_mobile_context();
$db = $ctx['db'];
$distId = $ctx['distributor_id'];
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

if ($method === 'GET') {
    // Match admin-retailer.php: the website directory is global and does not
    // filter retailer rows by distributor_id or retailer_distributor_mapping.
    $retailerId = max(0, (int)($_GET['retailer_id'] ?? $_GET['id'] ?? 0));
    $search = trim((string)($_GET['search'] ?? ''));
    $status = strtolower(trim((string)($_GET['status'] ?? '')));
    $category = strtoupper(trim((string)($_GET['category'] ?? $_GET['cat'] ?? 'ALL')));
    $salesmanId = max(0, (int)($_GET['salesman_id'] ?? 0));
    $page = max(1, (int)($_GET['page'] ?? 1));
    $limit = min(100, max(1, (int)($_GET['limit'] ?? 15)));
    $offset = ($page - 1) * $limit;
    $hasLoginHistory = dist_mobile_table_exists($db, 'login_history');

    if ($retailerId > 0) {
        $loginExpr = $hasLoginHistory
            ? "EXISTS(SELECT 1 FROM login_history lh WHERE lh.user_id = r.user_id)"
            : "0";
        $sql = "SELECT r.id, r.user_id, r.distributor_id, r.salesman_id,
                       r.name, r.shop_name, r.retailer_code, r.mobile, r.email,
                       r.address, r.city, r.state, r.pincode, r.gst, r.pan, r.photo, r.status,
                       r.category, r.credit_limit, r.credit_duration, r.discount,
                       r.current_balance, r.overdue_amount, r.monthly_purchase,
                       r.last_order_date, r.last_order_amount, r.last_order_status,
                       s.name AS salesman_name, r.date_reg,
                       (SELECT COUNT(*) FROM retailer_orders ro WHERE ro.user_id = r.user_id) AS total_orders,
                       (SELECT COALESCE(SUM(ro.total),0) FROM retailer_orders ro WHERE ro.user_id = r.user_id) AS lifetime_order_value,
                       {$loginExpr} AS has_logged_in
                FROM retailer r LEFT JOIN salesman s ON s.id = r.salesman_id
                WHERE r.id = ? LIMIT 1";
        $stmt = $db->prepare($sql);
        $stmt->bind_param('i', $retailerId);
        $stmt->execute();
        $row = $stmt->get_result()->fetch_assoc();
        $stmt->close();
        if (!$row) fail('Retailer not found.', 404);
        $photo = trim((string)($row['photo'] ?? ''));
        $row['photo_url'] = $photo !== '' ? dist_mobile_public_url('uploads/' . $photo) : null;
        foreach (['id','user_id','distributor_id','salesman_id','total_orders'] as $k) $row[$k] = isset($row[$k]) ? (int)$row[$k] : null;
        $row['has_logged_in'] = (bool)($row['has_logged_in'] ?? false);
        foreach (['credit_limit','credit_duration','discount','current_balance','overdue_amount','monthly_purchase','last_order_amount','lifetime_order_value'] as $k) $row[$k] = (float)($row[$k] ?? 0);
        unset($row['password']);
        ok(['retailer' => $row], 'Retailer details loaded successfully.');
    }

    // Website search supports name/email/mobile/retailer code and category.
    $where = [];
    $types = '';
    $params = [];
    if ($search !== '') {
        $where[] = '(r.name LIKE ? OR r.shop_name LIKE ? OR r.email LIKE ? OR r.mobile LIKE ? OR r.retailer_code LIKE ?)';
        $like = '%' . $search . '%';
        $types .= 'sssss';
        array_push($params, $like, $like, $like, $like, $like);
    }
    if (in_array($category, ['A','B','C','D'], true)) {
        $where[] = 'r.category = ?';
        $types .= 's';
        $params[] = $category;
    }
    // Optional app filter; does not alter the website-style overview cards.
    if (in_array($status, ['active','inactive'], true)) {
        if ($hasLoginHistory) {
            $where[] = ($status === 'active')
                ? 'EXISTS(SELECT 1 FROM login_history lhf WHERE lhf.user_id = r.user_id)'
                : 'NOT EXISTS(SELECT 1 FROM login_history lhf WHERE lhf.user_id = r.user_id)';
        } else {
            $where[] = ($status === 'active') ? "LOWER(r.status)='active'" : "LOWER(r.status) <> 'active'";
        }
    }
    if ($salesmanId > 0) {
        $where[] = 'r.salesman_id = ?';
        $types .= 'i';
        $params[] = $salesmanId;
    }
    $whereSql = $where ? (' WHERE ' . implode(' AND ', $where)) : '';

    $count = $db->prepare("SELECT COUNT(*) AS total FROM retailer r{$whereSql}");
    $countParams = $params;
    dist_mobile_bind($count, $types, $countParams);
    $count->execute();
    $total = (int)($count->get_result()->fetch_assoc()['total'] ?? 0);
    $count->close();

    $loginSelect = $hasLoginHistory
        ? "EXISTS(SELECT 1 FROM login_history lh WHERE lh.user_id = r.user_id)"
        : "0";
    $sql = "SELECT r.id, r.user_id, r.distributor_id, r.name, r.shop_name, r.retailer_code,
                   r.mobile, r.email, r.address, r.city, r.state, r.pincode, r.gst, r.pan,
                   r.photo, r.status, r.category, r.credit_limit, r.credit_duration, r.discount,
                   r.current_balance, r.overdue_amount, r.last_order_date, r.last_order_amount,
                   r.last_order_status, r.salesman_id, s.name AS salesman_name, r.date_reg,
                   (SELECT COUNT(*) FROM retailer_orders ro WHERE ro.user_id = r.user_id) AS total_orders,
                   (SELECT COALESCE(SUM(ro.total),0) FROM retailer_orders ro WHERE ro.user_id = r.user_id) AS lifetime_order_value,
                   {$loginSelect} AS has_logged_in
            FROM retailer r LEFT JOIN salesman s ON s.id = r.salesman_id
            {$whereSql} ORDER BY r.id DESC LIMIT ? OFFSET ?";
    $stmt = $db->prepare($sql);
    $listParams = $params;
    $listTypes = $types . 'ii';
    $listParams[] = $limit;
    $listParams[] = $offset;
    dist_mobile_bind($stmt, $listTypes, $listParams);
    $stmt->execute();
    $res = $stmt->get_result();
    $items = [];
    while ($r = $res->fetch_assoc()) {
        foreach (['id','user_id','distributor_id','salesman_id','total_orders'] as $k) $r[$k] = isset($r[$k]) ? (int)$r[$k] : null;
        $r['has_logged_in'] = (bool)($r['has_logged_in'] ?? false);
        foreach (['credit_limit','credit_duration','discount','current_balance','overdue_amount','last_order_amount','lifetime_order_value'] as $k) $r[$k] = (float)($r[$k] ?? 0);
        $r['photo_url'] = !empty($r['photo']) ? dist_mobile_public_url('uploads/' . $r['photo']) : null;
        $items[] = $r;
    }
    $stmt->close();

    // Exact website overview: total = all retailer rows; active = distinct
    // retailer user IDs present in login_history; inactive = total - active.
    $overviewTotalRes = $db->query('SELECT COUNT(*) AS total FROM retailer');
    $overviewTotal = (int)($overviewTotalRes->fetch_assoc()['total'] ?? 0);
    $overviewTotalRes->free();
    if ($hasLoginHistory) {
        $activeRes = $db->query('SELECT COUNT(DISTINCT r.user_id) AS active_total FROM retailer r INNER JOIN login_history lh ON r.user_id = lh.user_id');
        $overviewActive = (int)($activeRes->fetch_assoc()['active_total'] ?? 0);
        $activeRes->free();
    } else {
        $overviewActive = 0;
    }
    $summary = [
        'total' => $overviewTotal,
        'active' => $overviewActive,
        'inactive' => max(0, $overviewTotal - $overviewActive)
    ];

    ok([
        'distributor' => ['id' => $distId, 'user_id' => $ctx['user_id']],
        'summary' => $summary,
        'overview_cards' => [
            'total_retailers' => $summary['total'],
            'active_retailers' => $summary['active'],
            'inactive_retailers' => $summary['inactive']
        ],
        'retailers' => $items,
        'permissions' => ['can_view' => true, 'can_add' => true, 'can_update' => false, 'can_delete' => false],
        'pagination' => ['page' => $page, 'limit' => $limit, 'total' => $total, 'total_pages' => (int)ceil($total / max(1,$limit))]
    ], 'Retailers loaded successfully.');
}

if ($method !== 'POST') fail('Method not allowed.', 405);
$input = dist_mobile_input();
$action = strtolower(dist_mobile_str($input, 'action', 'create'));
if (!in_array($action, ['create','add','add_retailer'], true)) {
    if (in_array($action, ['update','edit','delete','remove','status'], true)) {
        fail('Distributor website permissions do not allow retailer edit or delete. Only create and view are available.', 403);
    }
    fail('Unsupported action. Use action=create.', 422);
}

$name = dist_mobile_str($input, 'name');
$shopName = dist_mobile_str($input, 'shop_name', $name);
$email = strtolower(dist_mobile_str($input, 'email'));
$mobile = preg_replace('/\s+/', '', dist_mobile_str($input, 'mobile'));
$password = dist_mobile_str($input, 'password');
if ($name === '' || $mobile === '' || $password === '') fail('Name, mobile and password are required.', 422);
if (!preg_match('/^[0-9+()\-]{8,20}$/', $mobile)) fail('Enter a valid mobile number.', 422, ['mobile' => 'Invalid mobile number.']);
if (strlen($password) < 6) fail('Password must contain at least 6 characters.', 422, ['password' => 'Minimum 6 characters.']);
if ($email !== '' && !filter_var($email, FILTER_VALIDATE_EMAIL)) fail('Enter a valid email address.', 422, ['email' => 'Invalid email address.']);

$category = strtoupper(dist_mobile_str($input, 'category', 'D'));
if (!in_array($category, ['A','B','C','D'], true)) fail('Invalid retailer category.', 422);
$status = strtolower(dist_mobile_str($input, 'status', 'active'));
if (!in_array($status, ['active','inactive'], true)) $status = 'active';
$retailerCode = dist_mobile_str($input, 'retailer_code');
if ($retailerCode !== '' && !preg_match('/^[NESW][A-Z0-9]{3}\d{2}\/\d{4}\/\d{4}$/', $retailerCode)) {
    fail('Invalid retailer code format.', 422, ['retailer_code' => 'Expected format like N7X245/2026/1234.']);
}
$salesmanId = max(0, (int)($input['salesman_id'] ?? 0));
if ($salesmanId > 0) {
    $check = $db->prepare("SELECT id FROM salesman WHERE id = ? AND LOWER(status) = 'active' LIMIT 1");
    $check->bind_param('i', $salesmanId); $check->execute();
    $exists = $check->get_result()->fetch_assoc(); $check->close();
    if (!$exists) fail('Selected salesman is not active or does not exist.', 422, ['salesman_id' => 'Choose an active salesman.']);
}

$creditDuration = max(0, min(365, (int)($input['credit_duration'] ?? 0)));
$creditLimit = max(0, (float)($input['credit_limit'] ?? 0));
$discount = max(0, min(100, (float)($input['discount'] ?? 0)));
$address = dist_mobile_str($input, 'address');
$city = dist_mobile_str($input, 'city');
$state = dist_mobile_str($input, 'state');
$pincode = dist_mobile_str($input, 'pincode');
$gst = strtoupper(dist_mobile_str($input, 'gst'));
$pan = strtoupper(dist_mobile_str($input, 'pan'));
$photo = dist_mobile_upload('photo', 'ret-api', ['image/jpeg'=>'jpg','image/png'=>'png','image/webp'=>'webp'], 5242880);
$photoValue = $photo ?? '';

// Duplicate check is explicit so the Flutter app receives a useful 409 rather than a SQL error.
$dupSql = "SELECT id FROM users WHERE mobile = ?" . ($email !== '' ? ' OR LOWER(email) = LOWER(?)' : '') . ' LIMIT 1';
$dup = $db->prepare($dupSql);
if ($email !== '') $dup->bind_param('ss', $mobile, $email); else $dup->bind_param('s', $mobile);
$dup->execute(); $duplicate = $dup->get_result()->fetch_assoc(); $dup->close();
if ($duplicate) fail('A user with this mobile number or email already exists.', 409);

$hash = password_hash($password, PASSWORD_DEFAULT);
$db->begin_transaction();
try {
    $stmt = $db->prepare("INSERT INTO users (name,email,mobile,password,user_type,date_reg,is_verified) VALUES (?,?,?,?,'retailer',NOW(),1)");
    $stmt->bind_param('ssss', $name, $email, $mobile, $hash);
    $stmt->execute(); $newUserId = (int)$db->insert_id; $stmt->close();

    $stmt = $db->prepare("INSERT INTO retailer
        (user_id,distributor_id,salesman_id,name,shop_name,address,state,city,pincode,email,mobile,password,gst,pan,photo,status,credit_duration,credit_limit,discount,category,retailer_code,date_reg)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,NOW())");
    $distIdForInsert = $distId;
    $stmt->bind_param('iiisssssssssssssiddss', $newUserId, $distIdForInsert, $salesmanId, $name, $shopName, $address, $state, $city, $pincode, $email, $mobile, $hash, $gst, $pan, $photoValue, $status, $creditDuration, $creditLimit, $discount, $category, $retailerCode);
    $stmt->execute(); $retailerDbId = (int)$db->insert_id; $stmt->close();

    if (dist_mobile_table_exists($db, 'retailer_distributor_mapping')) {
        $map = $db->prepare("INSERT INTO retailer_distributor_mapping (retailer_id,distributor_id,status,created_at) VALUES (?,?,'active',NOW())");
        $map->bind_param('ii', $retailerDbId, $distId); $map->execute(); $map->close();
    }

    $messages = [
        'Your Credit Limit has been set to ₹' . number_format($creditLimit, 2),
        'Your Credit Duration has been set to ' . $creditDuration . ' days',
        'Your Discount has been set to ' . $discount . '%'
    ];
    $notify = $db->prepare("INSERT INTO notifications (user_id,type,message,related_id,is_read,created_at) VALUES (?,'retailer',?,?,0,NOW())");
    foreach ($messages as $message) { $notify->bind_param('isi', $newUserId, $message, $retailerDbId); $notify->execute(); }
    $notify->close();
    $db->commit();
} catch (Throwable $e) {
    $db->rollback();
    if ($photo) { @unlink(dirname(__DIR__,3) . '/uploads/' . $photo); }
    error_log('[ozie-api] distributor retailer create failed: ' . $e->getMessage());
    fail('Unable to create retailer. Check the supplied details and try again.', 500);
}

ok([
    'retailer' => [
        'id' => $retailerDbId, 'user_id' => $newUserId, 'name' => $name, 'shop_name' => $shopName,
        'mobile' => $mobile, 'email' => $email, 'distributor_id' => $distId, 'salesman_id' => $salesmanId,
        'address' => $address, 'city' => $city, 'state' => $state, 'pincode' => $pincode,
        'category' => $category, 'status' => $status, 'credit_limit' => $creditLimit,
        'credit_duration' => $creditDuration, 'discount' => $discount, 'retailer_code' => $retailerCode,
        'photo_url' => $photo ? dist_mobile_public_url('uploads/' . $photo) : null
    ]
], 'Retailer created successfully.', 201);
