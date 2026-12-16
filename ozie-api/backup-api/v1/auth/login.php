<?php
/**
 * Ozie API — Ultimate Universal Login Endpoint
 * Endpoint: POST /v1/auth/login
 * 
 * Supports: retailer, distributor, manufacturer, brand, salesman, sales_team_leader, bank, admin
 * Fallbacks: MD5 passwords, Plain text passwords, and separate 'admin' table.
 */

if (!defined('OZIE_API')) { 
    http_response_code(403); 
    exit('Direct access not permitted.'); 
}

require_fields(['login_id', 'password']);

$loginId  = input_str('login_id');
$password = input_str('password');

$db = db();

// ── Universal Query Helpers (Crash-proof) ──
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
        } catch (\Throwable $e) {}
        return [];
    }
}
if (!function_exists('safe_one')) {
    function safe_one($db, string $sql, array $params = []): ?array {
        $rows = safe_query($db, $sql, $params);
        return !empty($rows) ? $rows[0] : null;
    }
}

$user = null;
$table_used = 'users';

// 1. Try finding in `users` table (Standard Users - Checks email or mobile)
$user = safe_one($db, "SELECT * FROM users WHERE email = ? OR mobile = ? LIMIT 1", [$loginId, $loginId]);

// 2. Fallback: Try `admin` table (Admins - Checks username only)
if (!$user) {
    $user = safe_one($db, "SELECT * FROM admin WHERE username = ? LIMIT 1", [$loginId]);
    if ($user) {
        $table_used = 'admin';
    }
}

// If user not found in both tables
if (!$user) {
    fail('Invalid email/mobile or password.', 401);
}

// 3. Universal Password Verification (Bypass strict hashing for legacy accounts)
$db_pass = $user['password'] ?? '';
$is_valid = false;

if (password_verify($password, $db_pass)) {
    $is_valid = true; // Standard Bcrypt
} elseif (md5($password) === $db_pass) {
    $is_valid = true; // Legacy MD5
} elseif ($password === $db_pass) {
    $is_valid = true; // Legacy Plain Text
}

// Fallback to framework's native matcher just in case it uses a custom salt
if (!$is_valid && function_exists('password_matches')) {
    $is_valid = password_matches($password, $db_pass);
}

if (!$is_valid) {
    fail('Invalid email/mobile or password.', 401);
}

$userId = (int)$user['id'];
$userType = '';

// 4. Role Resolution
if ($table_used === 'admin') {
    $userType = 'admin';
} else {
    $userType = strtolower(trim($user['user_type'] ?? ''));
    
    // Resolve missing roles dynamically from child tables
    if (empty($userType)) {
        if (safe_one($db, "SELECT id FROM retailer WHERE user_id = ? LIMIT 1", [$userId])) $userType = 'retailer';
        elseif (safe_one($db, "SELECT id FROM salesman WHERE user_id = ? LIMIT 1", [$userId])) $userType = 'salesman';
        elseif (safe_one($db, "SELECT id FROM distributor WHERE user_id = ? LIMIT 1", [$userId])) $userType = 'distributor';
        elseif (safe_one($db, "SELECT id FROM ozie_manufacturers WHERE user_id = ? LIMIT 1", [$userId])) $userType = 'manufacturer';
        elseif (safe_one($db, "SELECT id FROM brands WHERE user_id = ? LIMIT 1", [$userId])) $userType = 'brand';
        elseif (safe_one($db, "SELECT id FROM bank WHERE user_id = ? LIMIT 1", [$userId])) $userType = 'bank';
        elseif (safe_one($db, "SELECT id FROM sales_team_leader WHERE user_id = ? LIMIT 1", [$userId])) $userType = 'sales_team_leader';
    }
}

// 5. Build Next Screen / Routing Rules
$nextScreen = 'dashboard';
if ($userType === 'retailer') {
    $formFilled = (int)($user['retailer_form_filled'] ?? 0);
    if ($formFilled === 0) $nextScreen = 'user-role-selection';
    elseif ($formFilled === 1) $nextScreen = 'wait-for-approval';
    else $nextScreen = 'retailer-dashboard';
} elseif ($userType === 'distributor') { $nextScreen = 'distributor-dashboard';
} elseif ($userType === 'manufacturer') { $nextScreen = 'manufacturer-dashboard';
} elseif ($userType === 'brand') { $nextScreen = 'brand-dashboard';
} elseif ($userType === 'salesman') { $nextScreen = 'salesman-dashboard';
} elseif ($userType === 'sales_team_leader') { $nextScreen = 'sales-team-leader-dashboard';
} elseif ($userType === 'bank') { $nextScreen = 'bank-dashboard';
} elseif ($userType === 'admin') { $nextScreen = 'admin-dashboard'; }

// 6. Token Generation
if (function_exists('set_audit_context')) set_audit_context($db, $user);
$token = api_token_create($userId, input_str('device_name'));

// 7. Assemble Final Payload
$core_payload = function_exists('session_payload') ? session_payload($db, $user) : [];

if (!isset($core_payload['user'])) {
    $core_payload['user'] = [
        'id'        => $userId,
        'name'      => $user['name'] ?? ($user['username'] ?? 'Admin'),
        'email'     => $user['email'] ?? '',
        'mobile'    => $user['mobile'] ?? '',
        'user_type' => $userType
    ];
} else {
    $core_payload['user']['user_type'] = $userType; 
    $core_payload['user']['name'] = $user['name'] ?? ($user['username'] ?? 'Admin');
}

$final_payload = array_merge($token, $core_payload, [
    'next_screen'          => $nextScreen,
    'inquiry_submitted'    => !empty($user['inquiry_submitted']),
    'retailer_form_filled' => (int)($user['retailer_form_filled'] ?? 0)
]);

if (function_exists('ok')) {
    ok($final_payload, 'Login successful!');
} else {
    http_response_code(200);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode([
        'success' => true,
        'message' => 'Login successful!',
        'data'    => $final_payload,
        'errors'  => null
    ]);
    exit;
}