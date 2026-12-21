<?php
if (!defined('OZIE_API')) { http_response_code(403); exit; }

/** Shared distributor-only context and database helpers for Flutter endpoints. */
function dist_mobile_context(): array
{
    $user = require_auth();
    $db = db();
    $role = strtolower(trim((string)($user['user_type'] ?? '')));
    if ($role !== 'distributor' && $role !== '') {
        fail('This endpoint is available only to distributor accounts.', 403);
    }

    $uid = (int)($user['id'] ?? 0);

    // The production distributor table is not identical across all Orderezee
    // deployments. The website creates distributor rows with user_id, name,
    // email, mobile, status and credit_duration; distributor_id and salesman_id
    // are optional and may not exist on this table. Selecting those optional
    // fields unconditionally causes every mobile endpoint to fail with HTTP 500.
    // Select only columns that actually exist, while always requiring id/user_id.
    $selectColumns = ['id', 'user_id'];
    foreach (['distributor_id', 'salesman_id', 'name', 'email', 'mobile', 'status'] as $optionalColumn) {
        if (dist_mobile_column_exists($db, 'distributor', $optionalColumn)) {
            $selectColumns[] = $optionalColumn;
        }
    }
    $stmt = $db->prepare('SELECT ' . implode(', ', array_map(static function ($column) {
        return '`' . $column . '`';
    }, $selectColumns)) . ' FROM distributor WHERE user_id = ? LIMIT 1');
    $stmt->bind_param('i', $uid);
    $stmt->execute();
    $profile = $stmt->get_result()->fetch_assoc();
    $stmt->close();

    if (!$profile) fail('Distributor profile was not found for this account.', 403);
    if (strtolower((string)($profile['status'] ?? 'active')) !== 'active') {
        fail('Distributor account is inactive.', 403);
    }

    return ['db' => $db, 'user' => $user, 'profile' => $profile,
        'user_id' => $uid, 'distributor_id' => (int)$profile['id']];
}

/** Use only fixed SQL aliases such as r. The scope includes both legacy retailer.distributor_id and active mapping rows. */
function dist_mobile_retailer_scope(string $alias = 'r'): string
{
    if (!preg_match('/^[a-z][a-z0-9_]*$/i', $alias)) $alias = 'r';
    $db = db();
    $hasDirect = dist_mobile_column_exists($db, 'retailer', 'distributor_id');
    $hasMap = dist_mobile_table_exists($db, 'retailer_distributor_mapping')
        && dist_mobile_column_exists($db, 'retailer_distributor_mapping', 'retailer_id')
        && dist_mobile_column_exists($db, 'retailer_distributor_mapping', 'distributor_id');
    $mapStatus = $hasMap && dist_mobile_column_exists($db, 'retailer_distributor_mapping', 'status')
        ? " AND rdm.status = 'active'" : '';

    // Keep exactly two bind placeholders for compatibility with existing
    // distributor endpoints (they bind the authenticated distributor ID twice).
    if ($hasDirect && $hasMap) {
        return "({$alias}.distributor_id = ? OR EXISTS (
            SELECT 1 FROM retailer_distributor_mapping rdm
            WHERE rdm.retailer_id = {$alias}.id
              AND rdm.distributor_id = ?{$mapStatus}
        ))";
    }
    if ($hasDirect) {
        return "({$alias}.distributor_id = ? OR (? = 0 AND 1=0))";
    }
    if ($hasMap) {
        return "((? = 0 AND 1=0) OR EXISTS (
            SELECT 1 FROM retailer_distributor_mapping rdm
            WHERE rdm.retailer_id = {$alias}.id
              AND rdm.distributor_id = ?{$mapStatus}
        ))";
    }
    // Fail closed if there is no reliable distributor-to-retailer relation.
    return "((? = 0 AND 1=0) OR (? = 0 AND 1=0))";
}

function dist_mobile_bind(mysqli_stmt $stmt, string $types, array &$params): void
{
    if ($types === '' || !$params) return;
    $args = [$types];
    foreach ($params as $i => &$value) $args[] = &$value;
    unset($value);
    call_user_func_array([$stmt, 'bind_param'], $args);
}

function dist_mobile_table_columns(mysqli $db, string $table): array
{
    static $cache = [];
    if (!preg_match('/^[a-zA-Z0-9_]+$/', $table)) return [];
    $key = strtolower($table);
    if (array_key_exists($key, $cache)) return $cache[$key];

    // INFORMATION_SCHEMA is queried with a normal SELECT. Do not use prepared
    // SHOW COLUMNS / SHOW TABLES statements: MySQL does not permit these forms
    // in prepared statements on supported production versions.
    $stmt = $db->prepare(
        'SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS '
        . 'WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?'
    );
    $stmt->bind_param('s', $table);
    $stmt->execute();
    $result = $stmt->get_result();
    $columns = [];
    while ($row = $result->fetch_assoc()) {
        $columns[strtolower((string)$row['COLUMN_NAME'])] = true;
    }
    $stmt->close();
    $cache[$key] = $columns;
    return $columns;
}

function dist_mobile_table_exists(mysqli $db, string $table): bool
{
    return count(dist_mobile_table_columns($db, $table)) > 0;
}

function dist_mobile_column_exists(mysqli $db, string $table, string $column): bool
{
    if (!preg_match('/^[a-zA-Z0-9_]+$/', $column)) return false;
    $columns = dist_mobile_table_columns($db, $table);
    return isset($columns[strtolower($column)]);
}

function dist_mobile_input(): array
{
    return json_body();
}

function dist_mobile_str(array $input, string $key, string $default = ''): string
{
    $v = $input[$key] ?? $default;
    return is_scalar($v) ? trim((string)$v) : $default;
}

function dist_mobile_public_url(string $relative): string
{
    $relative = ltrim(str_replace('\\', '/', $relative), '/');
    $host = (string)($_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com');
    $host = preg_replace('/[^a-zA-Z0-9.:-]/', '', $host);
    $https = (!empty($_SERVER['HTTPS']) && strtolower((string)$_SERVER['HTTPS']) !== 'off') || (($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https');
    return ($https ? 'https://' : 'https://') . $host . '/' . $relative;
}

function dist_mobile_upload(string $field, string $prefix, array $allowedMimeToExt, int $maxBytes = 5242880): ?string
{
    if (empty($_FILES[$field]) || !is_array($_FILES[$field])) return null;
    $f = $_FILES[$field];
    if (($f['error'] ?? UPLOAD_ERR_NO_FILE) === UPLOAD_ERR_NO_FILE) return null;
    if (($f['error'] ?? UPLOAD_ERR_OK) !== UPLOAD_ERR_OK) fail('File upload failed.', 422, [$field => 'Upload error code ' . (int)$f['error']]);
    if (!is_uploaded_file($f['tmp_name'] ?? '')) fail('Invalid uploaded file.', 422);
    if ((int)($f['size'] ?? 0) > $maxBytes) fail('Uploaded file is too large.', 422, [$field => 'Maximum file size is ' . round($maxBytes / 1048576) . ' MB.']);

    $finfo = new finfo(FILEINFO_MIME_TYPE);
    $mime = $finfo->file($f['tmp_name']);
    if (!isset($allowedMimeToExt[$mime])) fail('Unsupported file type.', 422, [$field => 'Allowed types: ' . implode(', ', array_values($allowedMimeToExt))]);

    $ext = $allowedMimeToExt[$mime];
    $filename = $prefix . '_' . bin2hex(random_bytes(10)) . '.' . $ext;
    $root = dirname(__DIR__, 2);
    $uploadDir = $root . '/uploads';
    if (!is_dir($uploadDir) && !mkdir($uploadDir, 0755, true) && !is_dir($uploadDir)) {
        fail('Upload directory is unavailable.', 500);
    }
    if (!move_uploaded_file($f['tmp_name'], $uploadDir . '/' . $filename)) fail('Unable to save uploaded file.', 500);
    return $filename;
}

function dist_mobile_retailer_row(mysqli $db, int $distributorId, int $retailerId): ?array
{
    $scope = dist_mobile_retailer_scope('r');
    $sql = "SELECT r.* FROM retailer r WHERE r.id = ? AND {$scope} LIMIT 1";
    $stmt = $db->prepare($sql);
    $params = [$retailerId, $distributorId, $distributorId];
    dist_mobile_bind($stmt, 'iii', $params);
    $stmt->execute();
    $row = $stmt->get_result()->fetch_assoc() ?: null;
    $stmt->close();
    return $row;
}

function dist_mobile_invoice_retailer_allowed_sql(string $invoiceAlias = 'i'): string
{
    if (!preg_match('/^[a-z][a-z0-9_]*$/i', $invoiceAlias)) $invoiceAlias = 'i';
    $scope = dist_mobile_retailer_scope('r');
    return "EXISTS (
        SELECT 1 FROM retailer r
        WHERE (r.id = {$invoiceAlias}.retailer_id OR r.user_id = {$invoiceAlias}.retailer_id)
          AND {$scope}
    )";
}
