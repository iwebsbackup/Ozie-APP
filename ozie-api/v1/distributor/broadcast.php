<?php
require_once __DIR__ . '/../../core/distributor_mobile_helpers.php';

$ctx = dist_mobile_context();
$db = $ctx['db'];
$distId = (int)$ctx['distributor_id'];
$distUserId = (int)$ctx['user_id'];
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

function dist_broadcast_ensure_table(mysqli $db): void
{
    $sql = "CREATE TABLE IF NOT EXISTS distributor_broadcasts (
        id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
        distributor_id INT NOT NULL,
        distributor_user_id INT NOT NULL,
        target_mode VARCHAR(20) NOT NULL DEFAULT 'category',
        target_categories VARCHAR(64) NULL,
        target_retailer_ids TEXT NULL,
        recipient_count INT NOT NULL DEFAULT 0,
        title VARCHAR(255) NOT NULL,
        body TEXT NOT NULL,
        url VARCHAR(1024) NULL,
        photo_url VARCHAR(1024) NULL,
        video_url VARCHAR(1024) NULL,
        latitude DECIMAL(10,7) NULL,
        longitude DECIMAL(10,7) NULL,
        location_address VARCHAR(512) NULL,
        location_url VARCHAR(1024) NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        INDEX idx_dist_created (distributor_id, created_at)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci";
    $db->query($sql);
}

function dist_broadcast_upload(string $field, string $prefix, array $allowedMimeToExt, array $allowedFallbackExts, int $maxBytes): ?string
{
    if (empty($_FILES[$field]) || !is_array($_FILES[$field])) {
        return null;
    }
    $f = $_FILES[$field];
    if (($f['error'] ?? UPLOAD_ERR_NO_FILE) === UPLOAD_ERR_NO_FILE) {
        return null;
    }
    if (($f['error'] ?? UPLOAD_ERR_OK) !== UPLOAD_ERR_OK) {
        fail('File upload failed.', 422, [$field => 'Upload error code ' . (int)$f['error']]);
    }
    $tmp = (string)($f['tmp_name'] ?? '');
    if ($tmp === '' || !is_uploaded_file($tmp)) {
        fail('Invalid uploaded file.', 422);
    }
    if ((int)($f['size'] ?? 0) > $maxBytes) {
        fail('Uploaded file is too large.', 422, [$field => 'Maximum file size is ' . round($maxBytes / 1048576) . ' MB.']);
    }

    $ext = null;
    if (class_exists('finfo')) {
        $finfo = new finfo(FILEINFO_MIME_TYPE);
        $mime = strtolower((string)$finfo->file($tmp));
        if (isset($allowedMimeToExt[$mime])) {
            $ext = $allowedMimeToExt[$mime];
        }
    }
    if ($ext === null) {
        $origExt = strtolower((string)pathinfo((string)($f['name'] ?? ''), PATHINFO_EXTENSION));
        if (in_array($origExt, $allowedFallbackExts, true)) {
            $ext = $origExt;
        }
    }
    if ($ext === null) {
        fail('Unsupported file type.', 422, [$field => 'Allowed types: ' . implode(', ', array_unique(array_values($allowedFallbackExts)))]);
    }

    $siteRoot = dirname(__DIR__, 3);
    $subDir = 'uploads/broadcasts';
    $uploadDir = $siteRoot . DIRECTORY_SEPARATOR . 'uploads' . DIRECTORY_SEPARATOR . 'broadcasts';
    if (!is_dir($uploadDir) && !@mkdir($uploadDir, 0755, true) && !is_dir($uploadDir)) {
        fail('Upload directory is unavailable.', 500);
    }
    if (!is_writable($uploadDir)) {
        fail('Upload directory is not writable.', 500);
    }

    $filename = $prefix . '_' . bin2hex(random_bytes(10)) . '.' . $ext;
    if (!move_uploaded_file($tmp, $uploadDir . DIRECTORY_SEPARATOR . $filename)) {
        fail('Unable to save uploaded file.', 500);
    }
    return dist_mobile_public_url($subDir . '/' . $filename);
}

function dist_broadcast_parse_list($raw): array
{
    if (is_array($raw)) {
        $items = $raw;
    } else {
        $str = trim((string)$raw);
        if ($str === '') {
            return [];
        }
        $decoded = json_decode($str, true);
        $items = is_array($decoded) ? $decoded : explode(',', $str);
    }
    $out = [];
    foreach ($items as $item) {
        $v = trim((string)$item);
        if ($v !== '') {
            $out[] = $v;
        }
    }
    return array_values(array_unique($out));
}

dist_broadcast_ensure_table($db);

if ($method === 'GET') {
    $page = max(1, (int)($_GET['page'] ?? 1));
    $limit = min(50, max(1, (int)($_GET['limit'] ?? 20)));
    $offset = ($page - 1) * $limit;

    // Category breakdown for UI chips (A, B, C, D + total).
    $counts = ['ALL' => 0, 'A' => 0, 'B' => 0, 'C' => 0, 'D' => 0];
    $catSql = "SELECT UPPER(TRIM(COALESCE(category, ''))) AS cat, COUNT(DISTINCT user_id) AS cnt
               FROM retailer
               WHERE user_id IS NOT NULL AND user_id > 0
               GROUP BY UPPER(TRIM(COALESCE(category, '')))";
    if ($res = $db->query($catSql)) {
        while ($r = $res->fetch_assoc()) {
            $cat = (string)($r['cat'] ?? '');
            $cnt = (int)($r['cnt'] ?? 0);
            $counts['ALL'] += $cnt;
            if (isset($counts[$cat])) {
                $counts[$cat] = $cnt;
            }
        }
        $res->free();
    }

    $cStmt = $db->prepare("SELECT COUNT(*) AS total FROM distributor_broadcasts WHERE distributor_id = ?");
    $cStmt->bind_param('i', $distId);
    $cStmt->execute();
    $total = (int)($cStmt->get_result()->fetch_assoc()['total'] ?? 0);
    $cStmt->close();

    $lStmt = $db->prepare("SELECT * FROM distributor_broadcasts WHERE distributor_id = ? ORDER BY id DESC LIMIT ? OFFSET ?");
    $lStmt->bind_param('iii', $distId, $limit, $offset);
    $lStmt->execute();
    $res = $lStmt->get_result();
    $items = [];
    while ($row = $res->fetch_assoc()) {
        $row['id'] = (int)$row['id'];
        $row['distributor_id'] = (int)$row['distributor_id'];
        $row['distributor_user_id'] = (int)$row['distributor_user_id'];
        $row['recipient_count'] = (int)$row['recipient_count'];
        $row['latitude'] = $row['latitude'] !== null ? (float)$row['latitude'] : null;
        $row['longitude'] = $row['longitude'] !== null ? (float)$row['longitude'] : null;

        $cats = trim((string)($row['target_categories'] ?? ''));
        $rets = trim((string)($row['target_retailer_ids'] ?? ''));
        $mode = strtolower(trim((string)($row['target_mode'] ?? '')));
        if ($rets !== '' && $cats === '') {
            $mode = 'individual';
        } elseif ($cats !== '' && $rets === '') {
            $mode = 'category';
        } elseif (!in_array($mode, ['category', 'individual'], true)) {
            $mode = $rets !== '' ? 'individual' : 'category';
        }
        $row['target_mode'] = $mode;

        $items[] = $row;
    }
    $lStmt->close();

    ok([
        'category_counts' => $counts,
        'broadcasts' => $items,
        'pagination' => [
            'page' => $page,
            'limit' => $limit,
            'total' => $total,
            'total_pages' => (int)ceil($total / max(1, $limit)),
        ],
    ], 'Broadcast history loaded.');
}

if ($method !== 'POST') {
    fail('Method not allowed.', 405);
}

$input = array_merge(dist_mobile_input(), $_POST);

$targetMode = strtolower(dist_mobile_str($input, 'target_mode', 'category'));
if (!in_array($targetMode, ['category', 'individual'], true)) {
    fail('Invalid target_mode. Use category or individual.', 422);
}

$title = dist_mobile_str($input, 'title');
$body = dist_mobile_str($input, 'body');
if ($body === '') {
    $body = dist_mobile_str($input, 'message');
}
if ($title === '') {
    fail('Title is required.', 422, ['title' => 'Title is required.']);
}
if (mb_strlen($title) > 200) {
    fail('Title must be 200 characters or fewer.', 422, ['title' => 'Max 200 characters.']);
}
if ($body === '') {
    fail('Body message is required.', 422, ['body' => 'Body is required.']);
}

$url = dist_mobile_str($input, 'url');
if ($url !== '') {
    if (!preg_match('~^https?://~i', $url)) {
        $url = 'https://' . $url;
    }
    if (!filter_var($url, FILTER_VALIDATE_URL)) {
        fail('Please enter a valid URL.', 422, ['url' => 'Invalid URL format.']);
    }
}

$latRaw = dist_mobile_str($input, 'latitude');
$lngRaw = dist_mobile_str($input, 'longitude');
$lat = ($latRaw !== '' && is_numeric($latRaw)) ? (float)$latRaw : null;
$lng = ($lngRaw !== '' && is_numeric($lngRaw)) ? (float)$lngRaw : null;
$locationAddress = dist_mobile_str($input, 'location_address');
$locationUrl = dist_mobile_str($input, 'location_url');
if ($lat !== null && $lng !== null && $locationUrl === '') {
    $locationUrl = 'https://maps.google.com/?q=' . $lat . ',' . $lng;
}

// Resolve target retailer user IDs.
$categories = [];
$retailerIds = [];
$recipientUserIds = [];

if ($targetMode === 'category') {
    $rawCats = dist_broadcast_parse_list($input['categories'] ?? $input['category'] ?? 'ALL');
    foreach ($rawCats as $c) {
        $cu = strtoupper($c);
        if ($cu === 'ALL' || in_array($cu, ['A', 'B', 'C', 'D'], true)) {
            $categories[] = $cu;
        }
    }
    $categories = array_values(array_unique($categories));
    if (!$categories) {
        fail('Please select at least one retailer category (A, B, C, D or ALL).', 422, ['categories' => 'Select a category.']);
    }

    if (in_array('ALL', $categories, true)) {
        $res = $db->query("SELECT DISTINCT user_id FROM retailer WHERE user_id IS NOT NULL AND user_id > 0");
        while ($res && ($r = $res->fetch_assoc())) {
            $uid = (int)$r['user_id'];
            if ($uid > 0) $recipientUserIds[] = $uid;
        }
        if ($res) $res->free();
    } else {
        $ph = implode(',', array_fill(0, count($categories), '?'));
        $types = str_repeat('s', count($categories));
        $stmt = $db->prepare("SELECT DISTINCT user_id FROM retailer WHERE user_id IS NOT NULL AND user_id > 0 AND UPPER(TRIM(category)) IN ({$ph})");
        dist_mobile_bind($stmt, $types, $categories);
        $stmt->execute();
        $res = $stmt->get_result();
        while ($r = $res->fetch_assoc()) {
            $uid = (int)$r['user_id'];
            if ($uid > 0) $recipientUserIds[] = $uid;
        }
        $stmt->close();
    }
} else {
    $rawIds = dist_broadcast_parse_list($input['retailer_ids'] ?? $input['retailer_id'] ?? []);
    foreach ($rawIds as $rid) {
        $id = (int)$rid;
        if ($id > 0) $retailerIds[] = $id;
    }
    $retailerIds = array_values(array_unique($retailerIds));
    if (!$retailerIds) {
        fail('Please select at least one retailer.', 422, ['retailer_ids' => 'Select a retailer.']);
    }

    $ph = implode(',', array_fill(0, count($retailerIds), '?'));
    $types = str_repeat('i', count($retailerIds));
    $stmt = $db->prepare("SELECT DISTINCT user_id FROM retailer WHERE user_id IS NOT NULL AND user_id > 0 AND id IN ({$ph})");
    dist_mobile_bind($stmt, $types, $retailerIds);
    $stmt->execute();
    $res = $stmt->get_result();
    while ($r = $res->fetch_assoc()) {
        $uid = (int)$r['user_id'];
        if ($uid > 0) $recipientUserIds[] = $uid;
    }
    $stmt->close();
}

$recipientUserIds = array_values(array_unique($recipientUserIds));
if (!$recipientUserIds) {
    fail('No active retailer user accounts found for the selected target.', 422);
}

$photoUrl = dist_broadcast_upload(
    'photo',
    'bcast_img',
    ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp', 'image/gif' => 'gif'],
    ['jpg', 'jpeg', 'png', 'webp', 'gif'],
    10 * 1024 * 1024
);

$videoUrl = dist_broadcast_upload(
    'video',
    'bcast_vid',
    [
        'video/mp4' => 'mp4',
        'video/quicktime' => 'mov',
        'video/webm' => 'webm',
        'video/3gpp' => '3gp',
        'video/x-matroska' => 'mkv',
        'video/x-msvideo' => 'avi',
    ],
    ['mp4', 'mov', 'webm', '3gp', 'mkv', 'avi'],
    50 * 1024 * 1024
);

$targetCatsStr = $categories ? implode(',', $categories) : null;
$targetRetStr = $retailerIds ? implode(',', $retailerIds) : null;
$recipientCount = count($recipientUserIds);

$pushHelperFile = __DIR__ . '/../../core/push_helper.php';
$canPushNow = is_file($pushHelperFile);
if ($canPushNow) {
    require_once $pushHelperFile;
    $canPushNow = function_exists('push_key_path') && function_exists('send_push_users') && push_key_path() !== null;
}
$pushSentCount = 0;
$pushStatus = $canPushNow ? 'not_delivered' : 'service_account_missing';

$broadcastId = 0;
$firstNotifId = 0;
$notificationIds = [];
$db->begin_transaction();
try {
    $bStmt = $db->prepare(
        "INSERT INTO distributor_broadcasts
        (distributor_id, distributor_user_id, target_mode, target_categories, target_retailer_ids, recipient_count, title, body, url, photo_url, video_url, latitude, longitude, location_address, location_url, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NOW())"
    );
    $urlVal = $url !== '' ? $url : null;
    $locAddrVal = $locationAddress !== '' ? $locationAddress : null;
    $locUrlVal = $locationUrl !== '' ? $locationUrl : null;
    $bStmt->bind_param(
        'iisssisssssddss',
        $distId,
        $distUserId,
        $targetMode,
        $targetCatsStr,
        $targetRetStr,
        $recipientCount,
        $title,
        $body,
        $urlVal,
        $photoUrl,
        $videoUrl,
        $lat,
        $lng,
        $locAddrVal,
        $locUrlVal
    );
    $bStmt->execute();
    $broadcastId = (int)$db->insert_id;
    $bStmt->close();

    // Detect optional columns on `notifications` so inserts work on every deployment.
    $hasTitle = dist_mobile_column_exists($db, 'notifications', 'title');
    $hasImageUrl = dist_mobile_column_exists($db, 'notifications', 'image_url');
    $hasLink = dist_mobile_column_exists($db, 'notifications', 'link');
    $hasRelatedId = dist_mobile_column_exists($db, 'notifications', 'related_id');
    $hasPushSent = dist_mobile_column_exists($db, 'notifications', 'push_sent');
    $hasIsRead = dist_mobile_column_exists($db, 'notifications', 'is_read');

    $primaryLink = $urlVal ?? $videoUrl ?? $locUrlVal;
    $storedMessage = $hasTitle ? $body : ($title . "\n" . $body);

    $cols = ['user_id', 'type', 'message', 'created_at'];
    $placeholders = ['?', "'retailer'", '?', 'NOW()'];
    $baseTypes = 'is';
    $buildParams = static function (int $uid) use (
        $storedMessage, $hasTitle, $title, $hasImageUrl, $photoUrl,
        $hasLink, $primaryLink, $hasRelatedId, $broadcastId
    ): array {
        $p = [$uid, $storedMessage];
        if ($hasTitle) $p[] = $title;
        if ($hasImageUrl) $p[] = $photoUrl;
        if ($hasLink) $p[] = $primaryLink;
        if ($hasRelatedId) $p[] = $broadcastId;
        return $p;
    };

    if ($hasTitle) { $cols[] = 'title'; $placeholders[] = '?'; $baseTypes .= 's'; }
    if ($hasImageUrl) { $cols[] = 'image_url'; $placeholders[] = '?'; $baseTypes .= 's'; }
    if ($hasLink) { $cols[] = 'link'; $placeholders[] = '?'; $baseTypes .= 's'; }
    if ($hasRelatedId) { $cols[] = 'related_id'; $placeholders[] = '?'; $baseTypes .= 'i'; }
    if ($hasIsRead) { $cols[] = 'is_read'; $placeholders[] = '0'; }
    // Mark push_sent=1 when sending immediately below so push_cron.php does not duplicate.
    if ($hasPushSent) { $cols[] = 'push_sent'; $placeholders[] = $canPushNow ? '1' : '0'; }

    $nSql = 'INSERT INTO notifications (' . implode(', ', $cols) . ') VALUES (' . implode(', ', $placeholders) . ')';
    $nStmt = $db->prepare($nSql);
    foreach ($recipientUserIds as $uid) {
        $params = $buildParams($uid);
        dist_mobile_bind($nStmt, $baseTypes, $params);
        $nStmt->execute();
        $notificationIds[] = (int)$db->insert_id;
        if ($firstNotifId === 0) {
            $firstNotifId = (int)$db->insert_id;
        }
    }
    $nStmt->close();

    $db->commit();
} catch (\Throwable $e) {
    $db->rollback();
    error_log('[ozie-api] broadcast send failed: ' . $e->getMessage());
    fail('Unable to send broadcast notification. Please try again.', 500);
}

// Send FCM push immediately after DB commit so closed/background retailer apps receive it right away.
if ($canPushNow) {
    $pushBody = trim($body);
    if (mb_strlen($pushBody) > 180) {
        $pushBody = mb_substr($pushBody, 0, 177) . '...';
    }
    $pushData = [
        'notification_id' => $firstNotifId > 0 ? $firstNotifId : $broadcastId,
        'related_id' => $broadcastId,
        'broadcast_id' => $broadcastId,
    ];
    if (!empty($photoUrl)) $pushData['image'] = $photoUrl;
    if (!empty($primaryLink)) $pushData['link'] = $primaryLink;
    if (!empty($videoUrl)) $pushData['video_url'] = $videoUrl;
    if (!empty($locUrlVal)) $pushData['location_url'] = $locUrlVal;
    $pushSentCount = send_push_users($db, $recipientUserIds, $title, $pushBody, $pushData);
    $pushStatus = $pushSentCount > 0 ? 'sent' : 'not_delivered';
}

if ($pushSentCount === 0 && $hasPushSent && $notificationIds) {
    $ids = array_values(array_filter($notificationIds, static fn($id) => $id > 0));
    if ($ids) {
        $placeholders = implode(',', array_fill(0, count($ids), '?'));
        $resetStmt = $db->prepare("UPDATE notifications SET push_sent = 0 WHERE id IN ({$placeholders})");
        if ($resetStmt) {
            dist_mobile_bind($resetStmt, str_repeat('i', count($ids)), $ids);
            if (!$resetStmt->execute()) {
                error_log('[push] failed to reset unsent broadcast notifications');
            }
            $resetStmt->close();
        } else {
            error_log('[push] failed to prepare unsent broadcast retry');
        }
    }
}

$responseMessage = 'Broadcast saved for ' . $recipientCount . ' retailer(s).';
if ($pushStatus === 'sent') {
    $responseMessage .= ' FCM accepted ' . $pushSentCount . ' device message(s).';
} elseif ($pushStatus === 'service_account_missing') {
    $responseMessage .= ' Push was not sent: service-account key was not found on the server.';
} else {
    $responseMessage .= ' FCM accepted no device messages. Check registered device tokens and server FCM logs.';
}

ok([
    'broadcast_id' => $broadcastId,
    'recipient_count' => $recipientCount,
    'push_sent_count' => $pushSentCount,
    'push_status' => $pushStatus,
    'target_mode' => $targetMode,
    'categories' => $categories,
    'retailer_ids' => $retailerIds,
    'title' => $title,
    'body' => $body,
    'url' => $urlVal,
    'photo_url' => $photoUrl,
    'video_url' => $videoUrl,
    'latitude' => $lat,
    'longitude' => $lng,
    'location_address' => $locAddrVal,
    'location_url' => $locUrlVal,
], $responseMessage, 201);
