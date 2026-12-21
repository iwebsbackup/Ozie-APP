<?php
/**
 * notifications_all.php — ONE notifications API for ALL user types
 * (retailer, distributor, manufacturer, brand, salesman, sales_team_leader, bank).
 *
 * Same `notifications` table as admin broadcast + push_cron (FCM). Place in ozie-api routes folder
 * (next to retailer notifications.php) and register route e.g. v1/notifications.
 *
 * GET  ?page=1&limit=20            list + summary
 * GET  ?count_only=1               just unread count (badge)
 * POST action=mark_read    notification_ids=[1,2]
 * POST action=delete       notification_ids=[1,2]
 * POST action=mark_all_read | clear_read | delete_all
 */
if (!defined('OZIE_API')) exit('Direct access not permitted.');

$user     = require_auth();
$userId   = (int)($user['id'] ?? 0);
$userType = strtolower(trim((string)($user['user_type'] ?? '')));
if ($userType === '') $userType = 'retailer';
if ($userId <= 0) fail('Auth required.', 401);

$db = db();

// ---- input (form + json) ----
$input = $_POST;
$raw = file_get_contents('php://input');
if ($raw !== '' && $raw !== false) {
    $j = json_decode($raw, true);
    if (is_array($j)) $input = array_merge($input, $j);
}
$action = strtolower(trim((string)($input['action'] ?? ($_GET['action'] ?? ''))));

// ---- visibility rule (same as cron / retailer API) ----
// own rows only (user_id = me). type must be my user_type OR a common type.
const NA_COMMON = ['general', 'voice_order', 'cart_reminder', 'scheme', 'return'];
function na_where(): string {
    $in = "'" . implode("','", NA_COMMON) . "'";
    return "(user_id = ? OR user_id = 0) AND (type IS NULL OR type = '' OR LOWER(type) IN ($in) OR LOWER(type) = ?)";
}
function na_exec(mysqli $db, string $sql, string $types, array $params): int {
    $st = $db->prepare($sql);
    $st->bind_param($types, ...$params);
    $st->execute();
    $n = $st->affected_rows;
    $st->close();
    return $n;
}
function na_rows(mysqli $db, string $sql, string $types, array $params): array {
    $st = $db->prepare($sql);
    $st->bind_param($types, ...$params);
    $st->execute();
    $res = $st->get_result();
    $out = $res ? $res->fetch_all(MYSQLI_ASSOC) : [];
    $st->close();
    return $out;
}
function na_clean(string $s): string {
    if (strpos($s, 'â') !== false) {
        $f = @mb_convert_encoding($s, 'Windows-1252', 'UTF-8');
        if ($f !== false && $f !== '' && mb_check_encoding($f, 'UTF-8')) $s = $f;
    }
    if (!mb_check_encoding($s, 'UTF-8')) $s = mb_convert_encoding($s, 'UTF-8', 'Windows-1252');
    return trim(str_replace(["\\r\\n", "\\n", "\r\n", "\r"], "\n", $s));
}
function na_title(string $msg): string {
    $m = strtolower($msg);
    $map = [
        'draft order' => 'New Order for Review', 'dispatched' => 'Order Dispatched',
        'purchase order' => 'Purchase Order', ' po #' => 'Purchase Order',
        'payment' => 'Payment Update', 'collection' => 'Payment Update',
        'credit' => 'Credit Update', 'discount' => 'Discount Update',
        'return' => 'Return Update', 'loan' => 'Loan Update',
        'scheme' => 'Scheme Update', 'reward' => 'Scheme Update',
        'approved' => 'Approved', 'rejected' => 'Rejected',
        'cart' => 'Cart Reminder', 'voice' => 'Voice Order',
    ];
    foreach ($map as $k => $v) if (strpos($m, $k) !== false) return $v;
    return 'Ozie';
}
function na_category(string $msg): string {
    if (stripos($msg, 'voice') !== false || stripos($msg, 'cart') !== false) return 'Cart/Voice';
    if (stripos($msg, 'scheme') !== false || stripos($msg, 'reward') !== false) return 'Scheme';
    if (stripos($msg, 'return') !== false) return 'Return';
    if (stripos($msg, 'approved') !== false || stripos($msg, 'draft order') !== false || stripos($msg, 'submitted for your review') !== false) return 'Order';
    return 'General';
}

$W = na_where();

// ---- POST actions (only MY rows: a user can never touch user_id=0 shared rows) ----
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $ids = $input['notification_ids'] ?? [];
    if (!is_array($ids)) $ids = array_filter(explode(',', (string)$ids));
    $ids = array_values(array_filter(array_map('intval', $ids)));
    $idsSql = implode(',', $ids);

    switch ($action) {
        case 'mark_read':
            if (!$ids) fail('Notification IDs required.');
            na_exec($db, "UPDATE notifications SET is_read = 1 WHERE id IN ($idsSql) AND user_id = ? AND $W", 'iis', [$userId, $userId, $userType]);
            ok(null, count($ids) . ' notifications marked as read.');
        case 'delete':
            if (!$ids) fail('Notification IDs required.');
            na_exec($db, "DELETE FROM notifications WHERE id IN ($idsSql) AND user_id = ? AND $W", 'iis', [$userId, $userId, $userType]);
            ok(null, count($ids) . ' notifications deleted.');
        case 'mark_all_read':
            na_exec($db, "UPDATE notifications SET is_read = 1 WHERE user_id = ? AND $W", 'iis', [$userId, $userId, $userType]);
            ok(null, 'All notifications marked as read.');
        case 'clear_read':
            na_exec($db, "DELETE FROM notifications WHERE is_read = 1 AND user_id = ? AND $W", 'iis', [$userId, $userId, $userType]);
            ok(null, 'Read notifications cleared.');
        case 'delete_all':
            na_exec($db, "DELETE FROM notifications WHERE user_id = ? AND $W", 'iis', [$userId, $userId, $userType]);
            ok(null, 'All notifications deleted.');
        default:
            fail('Unknown action.');
    }
}

// ---- GET ----
$unreadRow = na_rows($db, "SELECT COUNT(*) AS c FROM notifications WHERE is_read = 0 AND $W", 'is', [$userId, $userType]);
$unread = (int)($unreadRow[0]['c'] ?? 0);

if (!empty($_GET['count_only'])) ok(['unread' => $unread], 'OK');

$limit  = max(1, min(100, (int)($_GET['limit'] ?? 20)));
$page   = max(1, (int)($_GET['page'] ?? 1));
$offset = ($page - 1) * $limit;

$totRow = na_rows($db, "SELECT COUNT(*) AS c FROM notifications WHERE $W", 'is', [$userId, $userType]);
$total  = (int)($totRow[0]['c'] ?? 0);

$list = na_rows($db, "SELECT * FROM notifications WHERE $W ORDER BY created_at DESC, id DESC LIMIT $offset, $limit", 'is', [$userId, $userType]);

$out = [];
foreach ($list as $n) {
    $msg   = na_clean((string)$n['message']);
    $title = na_clean((string)($n['title'] ?? ''));
    if ($title === '') $title = na_title($msg);
    $link = !empty($n['link']) ? $n['link'] : null;
    if ($link === null && $userType === 'retailer' && (stripos($msg, 'draft order') !== false || stripos($msg, 'submitted for your review') !== false || stripos($title, 'new order for review') !== false)) {
        $link = 'review_orders';
    }
    $out[] = [
        'id'         => (int)$n['id'],
        'title'      => $title,
        'message'    => $msg,
        'image_url'  => !empty($n['image_url']) ? $n['image_url'] : null,
        'link'       => $link,
        'type'       => $n['type'],
        'category'   => na_category($msg),
        'is_read'    => (bool)$n['is_read'],
        'related_id' => $n['related_id'],
        'is_broadcast' => !empty($n['broadcast_id']),
        'created_at' => $n['created_at'],
        'time_ago'   => date('d M, h:i A', strtotime($n['created_at'])),
    ];
}

ok([
    'user_type'     => $userType,
    'summary'       => ['total' => $total, 'unread' => $unread],
    'pagination'    => ['page' => $page, 'limit' => $limit, 'total_pages' => (int)ceil($total / $limit)],
    'notifications' => $out,
], 'Notifications loaded.');