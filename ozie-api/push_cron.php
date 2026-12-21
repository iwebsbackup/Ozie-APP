<?php
/**
 * push_cron.php  -  notifications table ki naye rows ko FCM push mein badalta hai.
 *
 * Rule = notifications.php (app API) jaisa:
 *   user ko wahi notification dikhta hai jiska
 *     user_id = user  (ya 0 = broadcast)
 *     AND type IN (user ka user_type, 'general', '', NULL, 'voice_order', 'cart_reminder', 'scheme', 'return')
 *   Wahi push bhi hota hai. In-app list aur push hamesha match karenge.
 *
 * - `push_sent` column (0 = bhejna baaki, 1 = ho gaya). Pehli run pe column banta hai
 *   aur purani saari rows 1 mark hoti hain (purane notifications ka spam nahi).
 *
 * Place: ozie-api/push_cron.php   +   ozie-api/core/push_helper.php
 * Cron (har 1 min):
 *   * * * * * wget -q -O /dev/null "https://demo.orderezee.com/ozie-api/push_cron.php?k=SECRET"
 */

$SECRET = 'oz9xK2mQ7vL4';

// Har kitne second mein naya notification check kare, aur ek run kitni der chale.
// Cron har 1 minute chalata hai; script andar loop karti hai => ~3 sec delay.
$POLL_EVERY = 3;
$RUN_FOR = (PHP_SAPI === 'cli') ? 57 : 50;   // web request ke liye thoda kam (server timeout)

if (PHP_SAPI !== 'cli' && ($_GET['k'] ?? '') !== $SECRET) {
    http_response_code(403);
    exit('forbidden');
}

@set_time_limit(0);
@ignore_user_abort(true);

define('OZIE_API', true);
require __DIR__ . '/core/bootstrap.php';
require_once __DIR__ . '/core/push_helper.php';

$db = db();
if (!($db instanceof mysqli))
    exit("no mysqli\n");
@$db->set_charset('utf8mb4');

// overlap lock
$lock = fopen(sys_get_temp_dir() . '/ozie_push_cron.lock', 'c');
if (!$lock || !flock($lock, LOCK_EX | LOCK_NB))
    exit("busy\n");

// ---- push_sent column: pehli baar setup ----
$cols = [];
$r = $db->query("SHOW COLUMNS FROM notifications");
while ($r && ($c = $r->fetch_assoc()))
    $cols[$c['Field']] = true;
if (!$cols)
    exit("notifications table not found\n");

if (empty($cols['push_sent'])) {
    $db->query("ALTER TABLE notifications ADD COLUMN push_sent TINYINT(1) NOT NULL DEFAULT 0, ADD INDEX idx_push_sent (push_sent)");
    $db->query("UPDATE notifications SET push_sent = 1");
    exit("setup done: push_sent added, old rows marked sent\n");
}

if (push_key_path() === null) {
    exit("firebase-service-account.json not found\n");
}

// ---- helpers ----
const PUSH_COMMON_TYPES = ['general', '', 'voice_order', 'cart_reminder', 'scheme', 'return'];

function push_clean_text(string $s): string
{
    // latin1 table mein UTF-8 bytes ulte aaye ho sakte hain (â‚¹ = ₹)
    if (strpos($s, 'â') !== false) {
        $fixed = @mb_convert_encoding($s, 'Windows-1252', 'UTF-8');
        if ($fixed !== false && $fixed !== '' && mb_check_encoding($fixed, 'UTF-8'))
            $s = $fixed;
    }
    if (!mb_check_encoding($s, 'UTF-8')) {
        $s = mb_convert_encoding($s, 'UTF-8', 'Windows-1252');
    }
    $s = str_replace(["\\r\\n", "\\n", "\r\n", "\r"], "\n", $s);
    return trim($s);
}

function push_title_for(string $msg): string
{
    $m = strtolower($msg);
    if (strpos($m, 'draft order') !== false)
        return 'New Order for Review';
    if (strpos($m, 'dispatched') !== false)
        return 'Order Dispatched';
    if (strpos($m, 'purchase order') !== false || strpos($m, ' po #') !== false)
        return 'Purchase Order';
    if (strpos($m, 'payment') !== false || strpos($m, 'collection') !== false)
        return 'Payment Update';
    if (strpos($m, 'credit') !== false)
        return 'Credit Update';
    if (strpos($m, 'discount') !== false)
        return 'Discount Update';
    if (strpos($m, 'return') !== false)
        return 'Return Update';
    if (strpos($m, 'loan') !== false)
        return 'Loan Update';
    if (strpos($m, 'scheme') !== false || strpos($m, 'reward') !== false)
        return 'Scheme Update';
    if (strpos($m, 'approved') !== false)
        return 'Approved';
    if (strpos($m, 'rejected') !== false)
        return 'Rejected';
    if (strpos($m, 'cart') !== false)
        return 'Cart Reminder';
    if (strpos($m, 'voice') !== false)
        return 'Voice Order';
    return 'Ozie';
}

// user_id -> user_type (cache)
$utCache = [];
function push_user_type(mysqli $db, int $uid): ?string
{
    global $utCache;
    if (array_key_exists($uid, $utCache))
        return $utCache[$uid];
    $st = $db->prepare("SELECT user_type FROM users WHERE id = ? LIMIT 1");
    $st->bind_param('i', $uid);
    $st->execute();
    $row = $st->get_result()->fetch_assoc();
    $st->close();
    // API jaisa: khaali ho to 'retailer'
    $t = $row ? strtolower(trim((string) $row['user_type'])) : null;
    if ($row && $t === '')
        $t = 'retailer';
    return $utCache[$uid] = $t;   // null = user hi nahi mila
}

// ---- purani (>1 din) unsent rows bina bheje band ----
$db->query("UPDATE notifications SET push_sent = 1 WHERE push_sent = 0 AND created_at < (NOW() - INTERVAL 1 DAY)");

function push_process_batch(mysqli $db): array
{
    $sent = 0;
    $skipped = 0;
    // ---- naye rows ----
    $rows = $db->query(
        "SELECT *
           FROM notifications
          WHERE push_sent = 0
          ORDER BY id ASC LIMIT 50"
    );

    while ($rows && ($n = $rows->fetch_assoc())) {
        $id = (int) $n['id'];

        // claim: ek hi run bheje
        $claim = $db->prepare("UPDATE notifications SET push_sent = 1 WHERE id = ? AND push_sent = 0");
        $claim->bind_param('i', $id);
        $claim->execute();
        $got = $claim->affected_rows === 1;
        $claim->close();
        if (!$got)
            continue;

        $uid = (int) $n['user_id'];
        $type = strtolower(trim((string) ($n['type'] ?? '')));
        $isCommon = in_array($type, PUSH_COMMON_TYPES, true);

        // kisko jana chahiye (API ke rule ke hisaab se)
        $audience = null;
        $ut = null;
        if ($uid > 0) {
            $ut = push_user_type($db, $uid);
            if ($ut === null || (!$isCommon && $type !== $ut)) {
                $skipped++;
                continue;
            }
        } else {
            // broadcast: common type = sab, warna sirf us user_type wale
            if (!$isCommon)
                $audience = $type;
        }

        $body = push_clean_text((string) $n['message']);
        if ($body === '') {
            $skipped++;
            continue;
        }
        if (mb_strlen($body) > 180)
            $body = mb_substr($body, 0, 177) . '...';

        $data = ['notification_id' => $id];
        if ($n['related_id'] !== null)
            $data['related_id'] = $n['related_id'];
        if (!empty($n['image_url']))
            $data['image'] = $n['image_url'];
        if (!empty($n['link']))
            $data['link'] = $n['link'];

        // admin broadcast has its own title; old rows fall back to keyword title
        $title = push_clean_text((string) ($n['title'] ?? ''));

        // Enrich distributor broadcast push notifications with photo/video/url/location
        $rid = (int) ($n['related_id'] ?? 0);
        if ($rid > 0 && $type === 'retailer') {
            $bt = $db->query("SHOW TABLES LIKE 'distributor_broadcasts'");
            if ($bt && $bt->num_rows > 0) {
                $bs = $db->prepare("SELECT title, body, url, photo_url, video_url, location_url FROM distributor_broadcasts WHERE id = ? LIMIT 1");
                if ($bs) {
                    $bs->bind_param('i', $rid);
                    $bs->execute();
                    $bcast = $bs->get_result()->fetch_assoc();
                    $bs->close();
                    if ($bcast) {
                        $bTitle = push_clean_text((string) ($bcast['title'] ?? ''));
                        $bBody = push_clean_text((string) ($bcast['body'] ?? ''));
                        $matches = ($title !== '' && $bTitle !== '' && $title === $bTitle)
                            || ($bBody !== '' && $body === $bBody)
                            || ($bTitle !== '' && stripos($body, $bTitle) === 0);
                        if ($matches) {
                            if ($title === '' && $bTitle !== '')
                                $title = $bTitle;
                            if (empty($data['image']) && !empty($bcast['photo_url']))
                                $data['image'] = $bcast['photo_url'];
                            if (!empty($bcast['video_url']))
                                $data['video_url'] = $bcast['video_url'];
                            if (!empty($bcast['location_url']))
                                $data['location_url'] = $bcast['location_url'];
                            if (empty($data['link'])) {
                                $fallbackLink = $bcast['url'] ?: ($bcast['video_url'] ?: ($bcast['location_url'] ?: ''));
                                if ($fallbackLink !== '')
                                    $data['link'] = $fallbackLink;
                            }
                        }
                    }
                }
            }
        }

        if ($title === '')
            $title = push_title_for($body);
        if (empty($data['link']) && ($type === 'retailer' || (($ut ?? '') === 'retailer')) && (stripos($body, 'draft order') !== false || stripos($body, 'submitted for your review') !== false || stripos($title, 'new order for review') !== false)) {
            $data['link'] = 'review_orders';
        }

        send_push($db, $uid, $title, $body, $data, $audience);
        $sent++;
    }

    return [$sent, $skipped];
}

// ---- loop: ~3 sec mein naya notification pakadta hai ----
$sent = 0;
$skipped = 0;
$until = time() + $RUN_FOR;
do {
    [$a, $b] = push_process_batch($db);
    $sent += $a;
    $skipped += $b;
    if (time() + $POLL_EVERY >= $until)
        break;
    sleep($POLL_EVERY);
} while (time() < $until);

echo "sent: $sent, skipped: $skipped\n";