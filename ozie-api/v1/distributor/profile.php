<?php
/**
 * Ozie API — Distributor Profile
 * GET  /ozie-api/index.php?route=v1/distributor/profile
 * POST /ozie-api/index.php?route=v1/distributor/profile
 * Auth: Bearer token belonging to an active distributor account.
 *
 * Mirrors the website profile.php behavior for distributor accounts:
 * - users: name, email, mobile
 * - distributor: name, email, mobile, address, city, state, pincode, photo
 * - profile photo files are stored under the website /uploads/ directory.
 */

if (!defined('OZIE_API')) {
    fail('Direct access is not permitted.', 403);
}

$user = require_auth();
$userId = (int)($user['id'] ?? 0);
$userType = strtolower(trim((string)($user['user_type'] ?? '')));
if ($userId <= 0) fail('Invalid authenticated user.', 401);
// Some legacy accounts have an empty users.user_type; the distributor child row
// is the authoritative role fallback used by the website login flow.
if ($userType !== '' && $userType !== 'distributor') fail('This endpoint is available to distributor accounts only.', 403);

$db = db();
if (!$db instanceof mysqli) fail('Database connection is unavailable.', 503);

/** Read table columns safely; schema cache is per request. */
function ozie_distributor_profile_columns(mysqli $db, string $table): array
{
    static $cache = [];
    if (!in_array($table, ['users', 'distributor'], true)) return [];
    if (isset($cache[$table])) return $cache[$table];
    $columns = [];
    $res = $db->query("SHOW COLUMNS FROM `{$table}`");
    if ($res instanceof mysqli_result) {
        while ($row = $res->fetch_assoc()) {
            if (!empty($row['Field'])) $columns[] = (string)$row['Field'];
        }
        $res->free();
    }
    return $cache[$table] = $columns;
}

function ozie_distributor_profile_bind(mysqli_stmt $stmt, array &$values): void
{
    if (!$values) return;
    $types = '';
    foreach ($values as $value) {
        $types .= is_int($value) ? 'i' : (is_float($value) ? 'd' : 's');
    }
    $args = [&$types];
    foreach ($values as &$value) $args[] = &$value;
    unset($value);
    if (!call_user_func_array([$stmt, 'bind_param'], $args)) {
        throw new RuntimeException('Unable to bind profile query parameters.');
    }
}

function ozie_distributor_profile_photo_url(?string $photo): ?string
{
    $photo = trim((string)$photo);
    if ($photo === '') return null;
    if (preg_match('#^https?://#i', $photo)) return $photo;
    $base = rtrim((string)config('public_base_url', ''), '/');
    if ($base === '') {
        $scheme = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https' : 'https';
        $host = (string)($_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com');
        $base = $scheme . '://' . $host;
    }
    // Website profile.php stores only the filename and serves it from /uploads/.
    return $base . '/uploads/' . rawurlencode(basename($photo));
}

function ozie_distributor_profile_load(mysqli $db, int $userId, array $authUser): array
{
    $userCols = ozie_distributor_profile_columns($db, 'users');
    $distCols = ozie_distributor_profile_columns($db, 'distributor');
    foreach (['id', 'name', 'email', 'mobile', 'user_type'] as $required) {
        if (!in_array($required, $userCols, true)) {
            throw new RuntimeException('The users profile schema is incomplete.');
        }
    }
    foreach (['id', 'user_id'] as $required) {
        if (!in_array($required, $distCols, true)) {
            throw new RuntimeException('The distributor profile schema is incomplete.');
        }
    }

    $userSelect = ['id', 'name', 'email', 'mobile', 'user_type'];
    foreach (['date_reg', 'is_verified', 'profile_photo'] as $optional) {
        if (in_array($optional, $userCols, true)) $userSelect[] = $optional;
    }
    $sql = 'SELECT ' . implode(', ', array_map(static function ($c) { return '`' . $c . '`'; }, $userSelect)) . ' FROM users WHERE id = ? LIMIT 1';
    $stmt = $db->prepare($sql);
    $stmt->bind_param('i', $userId);
    $stmt->execute();
    $u = $stmt->get_result()->fetch_assoc();
    $stmt->close();
    if (!$u) fail('User account was not found.', 404);

    $distSelect = ['id', 'user_id'];
    // These are the exact fields read by the website profile.php for role sub-profiles.
    foreach (['name', 'email', 'mobile', 'address', 'city', 'state', 'pincode', 'photo', 'distributor_id'] as $optional) {
        if (in_array($optional, $distCols, true)) $distSelect[] = $optional;
    }
    // Useful account metadata, returned only when present in this installation.
    foreach (['status', 'created_at', 'updated_at'] as $optional) {
        if (in_array($optional, $distCols, true)) $distSelect[] = $optional;
    }
    $sql = 'SELECT ' . implode(', ', array_map(static function ($c) { return '`' . $c . '`'; }, array_unique($distSelect))) . ' FROM distributor WHERE user_id = ? LIMIT 1';
    $stmt = $db->prepare($sql);
    $stmt->bind_param('i', $userId);
    $stmt->execute();
    $d = $stmt->get_result()->fetch_assoc();
    $stmt->close();
    if (!$d) fail('Distributor profile was not found for this account.', 404);
    if (strtolower((string)($d['status'] ?? 'active')) === 'inactive') {
        fail('This distributor account is inactive.', 403);
    }

    $photo = (string)($d['photo'] ?? ($u['profile_photo'] ?? ''));
    $name = trim((string)($u['name'] ?? ''));

    return [
        'user' => [
            'id' => (int)$u['id'],
            'name' => $u['name'] ?? null,
            'email' => $u['email'] ?? null,
            'mobile' => $u['mobile'] ?? null,
            'user_type' => $u['user_type'] ?? 'distributor',
            'is_verified' => isset($u['is_verified']) ? ((int)$u['is_verified'] === 1) : null,
            'member_since' => $u['date_reg'] ?? null,
        ],
        'distributor' => [
            'id' => (int)$d['id'],
            'name' => $d['name'] ?? ($u['name'] ?? null),
            'email' => $d['email'] ?? ($u['email'] ?? null),
            'mobile' => $d['mobile'] ?? ($u['mobile'] ?? null),
            'address' => $d['address'] ?? null,
            'city' => $d['city'] ?? null,
            'state' => $d['state'] ?? null,
            'pincode' => $d['pincode'] ?? null,
            'code' => $d['distributor_id'] ?? null,
            'status' => $d['status'] ?? null,
            'photo' => $photo !== '' ? $photo : null,
            'photo_url' => ozie_distributor_profile_photo_url($photo),
            'created_at' => $d['created_at'] ?? null,
            'updated_at' => $d['updated_at'] ?? null,
        ],
        'editable_fields' => ['name', 'email', 'mobile', 'address', 'city', 'state', 'pincode', 'profile_photo'],
    ];
}

$distCols = ozie_distributor_profile_columns($db, 'distributor');
$userCols = ozie_distributor_profile_columns($db, 'users');
if (!in_array('user_id', $distCols, true) || !in_array('id', $distCols, true)) {
    fail('Distributor profile schema is unavailable.', 503);
}

$method = strtoupper((string)($_SERVER['REQUEST_METHOD'] ?? 'GET'));
if ($method === 'GET') {
    $profile = ozie_distributor_profile_load($db, $userId, $user);
    ok($profile, 'Distributor profile loaded successfully.');
}
if ($method !== 'POST') {
    header('Allow: GET, POST, OPTIONS');
    fail('Method not allowed.', 405);
}

// Confirm the authenticated user has an active distributor child profile before any write.
$existingProfile = ozie_distributor_profile_load($db, $userId, $user);
$body = json_body();
$allowed = ['name', 'email', 'mobile', 'address', 'city', 'state', 'pincode'];
$changes = [];
foreach ($allowed as $field) {
    if (array_key_exists($field, $body)) {
        if (!is_scalar($body[$field]) && $body[$field] !== null) {
            fail('Invalid value for ' . $field . '.', 422, [$field => 'Must be a string.']);
        }
        $changes[$field] = trim((string)($body[$field] ?? ''));
    }
}

$upload = $_FILES['profile_photo'] ?? null;
$hasUpload = is_array($upload) && (int)($upload['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_NO_FILE;
if (!$changes && !$hasUpload) fail('No profile fields or profile photo were provided.', 422);

$errors = [];
if (isset($changes['name']) && ($changes['name'] === '' || strlen($changes['name']) > 100)) $errors['name'] = 'Name is required and must be at most 100 characters.';
if (isset($changes['email']) && ($changes['email'] === '' || strlen($changes['email']) > 254 || !filter_var($changes['email'], FILTER_VALIDATE_EMAIL))) $errors['email'] = 'Enter a valid email address.';
if (isset($changes['mobile']) && !preg_match('/^[0-9+()\-\s]{7,20}$/', $changes['mobile'])) $errors['mobile'] = 'Enter a valid mobile number.';
if (isset($changes['address']) && strlen($changes['address']) > 1500) $errors['address'] = 'Address must be at most 1500 characters.';
if (isset($changes['city']) && strlen($changes['city']) > 100) $errors['city'] = 'City must be at most 100 characters.';
if (isset($changes['state']) && strlen($changes['state']) > 100) $errors['state'] = 'State must be at most 100 characters.';
if (isset($changes['pincode']) && $changes['pincode'] !== '' && !preg_match('/^[0-9A-Za-z -]{3,12}$/', $changes['pincode'])) $errors['pincode'] = 'Enter a valid pincode.';
foreach (['address', 'city', 'state', 'pincode'] as $profileField) {
    if (array_key_exists($profileField, $changes) && !in_array($profileField, $distCols, true)) {
        $errors[$profileField] = 'This field is not available in the distributor profile schema.';
    }
}
if ($errors) fail('Please correct the profile fields.', 422, $errors);

// Check account identity collisions before writing changes.
foreach (['email', 'mobile'] as $identityField) {
    if (isset($changes[$identityField]) && in_array($identityField, $userCols, true)) {
        $sql = "SELECT id FROM users WHERE `{$identityField}` = ? AND id <> ? LIMIT 1";
        $stmt = $db->prepare($sql);
        $stmt->bind_param('si', $changes[$identityField], $userId);
        $stmt->execute();
        $duplicate = $stmt->get_result()->fetch_assoc();
        $stmt->close();
        if ($duplicate) fail(ucfirst($identityField) . ' is already registered with another account.', 409, [$identityField => 'Already in use.']);
    }
}

$newPhotoName = null;
$newPhotoPath = null;
if ($hasUpload) {
    $err = (int)($upload['error'] ?? UPLOAD_ERR_NO_FILE);
    if ($err !== UPLOAD_ERR_OK) fail('Profile photo upload failed.', 422, ['profile_photo' => 'Upload error code ' . $err . '.']);
    if ((int)($upload['size'] ?? 0) > 5 * 1024 * 1024) fail('Profile photo must be 5 MB or smaller.', 422);
    if (!in_array('photo', $distCols, true)) fail('Profile photo is not supported by this distributor profile schema.', 422);
    $tmp = (string)($upload['tmp_name'] ?? '');
    if ($tmp === '' || !is_uploaded_file($tmp)) fail('Invalid profile photo upload.', 422);
    $finfo = function_exists('finfo_open') ? finfo_open(FILEINFO_MIME_TYPE) : false;
    $mime = $finfo ? finfo_file($finfo, $tmp) : '';
    if ($finfo) finfo_close($finfo);
    $mimeMap = ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/gif' => 'gif', 'image/webp' => 'webp'];
    if (!isset($mimeMap[$mime]) || @getimagesize($tmp) === false) fail('Only valid JPG, PNG, GIF and WEBP images are allowed.', 422);
    $extension = $mimeMap[$mime];
    $documentRoot = trim((string)($_SERVER['DOCUMENT_ROOT'] ?? ''));
    if ($documentRoot === '') $documentRoot = dirname(__DIR__, 3);
    $uploadDir = rtrim($documentRoot, DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR . 'uploads';
    if (!is_dir($uploadDir) && !@mkdir($uploadDir, 0755, true) && !is_dir($uploadDir)) {
        fail('Profile photo storage is unavailable.', 500);
    }
    if (!is_writable($uploadDir)) fail('Profile photo storage is not writable.', 500);
    $newPhotoName = 'profile_' . $userId . '_' . bin2hex(random_bytes(8)) . '.' . $extension;
    $newPhotoPath = $uploadDir . DIRECTORY_SEPARATOR . $newPhotoName;
    if (!move_uploaded_file($tmp, $newPhotoPath)) fail('Unable to save profile photo.', 500);
}

$db->begin_transaction();
try {
    $userUpdates = [];
    foreach (['name', 'email', 'mobile'] as $field) {
        if (array_key_exists($field, $changes) && in_array($field, $userCols, true)) $userUpdates[$field] = $changes[$field];
    }
    if ($userUpdates) {
        $sets = [];
        $values = [];
        foreach ($userUpdates as $field => $value) {
            $sets[] = "`{$field}` = ?";
            $values[] = $value;
        }
        $values[] = $userId;
        $stmt = $db->prepare('UPDATE users SET ' . implode(', ', $sets) . ' WHERE id = ?');
        ozie_distributor_profile_bind($stmt, $values);
        $stmt->execute();
        $stmt->close();
    }

    $distUpdates = [];
    foreach (['name', 'email', 'mobile', 'address', 'city', 'state', 'pincode'] as $field) {
        if (array_key_exists($field, $changes) && in_array($field, $distCols, true)) $distUpdates[$field] = $changes[$field];
    }
    if ($newPhotoName !== null) $distUpdates['photo'] = $newPhotoName;
    if ($distUpdates) {
        $sets = [];
        $values = [];
        foreach ($distUpdates as $field => $value) {
            $sets[] = "`{$field}` = ?";
            $values[] = $value;
        }
        $values[] = $userId;
        $stmt = $db->prepare('UPDATE distributor SET ' . implode(', ', $sets) . ' WHERE user_id = ?');
        ozie_distributor_profile_bind($stmt, $values);
        $stmt->execute();
        $affected = $stmt->affected_rows;
        $stmt->close();
        // A row may have identical values; existence was checked by the profile GET.
    }

    $db->commit();
} catch (Throwable $e) {
    $db->rollback();
    if ($newPhotoPath && is_file($newPhotoPath)) @unlink($newPhotoPath);
    error_log('[ozie-distributor-profile] Update failed: ' . $e->getMessage());
    fail('Unable to update distributor profile. Please try again.', 500);
}

$profile = ozie_distributor_profile_load($db, $userId, $user);
ok($profile, 'Distributor profile updated successfully.');
