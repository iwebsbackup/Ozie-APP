<?php
/**
 * push_helper.php  -  FCM v1 push, no composer.
 *
 * Use:
 *   require_once '/path/to/push_helper.php';
 *   send_push($conn, $userId, 'Order approved', 'Your order #123 is approved', ['related_id' => 123]);
 *   send_push($conn, 0, 'New scheme', 'Check it out');   // user_id 0 = all devices
 *
 * $conn = mysqli connection.
 * Never throws: push failure must not break the main flow.
 */

function push_key_path(): ?string
{
    // Option 1: fixed path (recommended). Set it here once.
    $fixed = '/var/www/ce53788d-8383-418a-b029-e9478ccb4ced/secrets/firebase-service-account.json';
    if ($fixed !== '' && @is_file($fixed) && @is_readable($fixed))
        return $fixed;

    // Option 2: search parent folders for /secrets/firebase-service-account.json or firebase-service-account.json
    $dir = __DIR__;
    for ($i = 0; $i < 8; $i++) {
        $p = $dir . '/secrets/firebase-service-account.json';
        if (@is_file($p) && @is_readable($p))
            return $p;
        $direct = $dir . '/firebase-service-account.json';
        if (@is_file($direct) && @is_readable($direct))
            return $direct;
        $parent = dirname($dir);
        if ($parent === $dir)
            break;
        $dir = $parent;
    }
    return null;
}

/** Normalize image URL for FCM v1 (must be valid public http/https URL, else omitted). */
function push_normalize_image_url(string $raw): string
{
    $s = trim($raw);
    if ($s === '')
        return '';
    if (!preg_match('#^https?://#i', $s)) {
        $host = preg_replace('/[^a-zA-Z0-9.:-]/', '', (string) ($_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com'));
        if ($host === '')
            $host = 'demo.orderezee.com';
        $s = 'https://' . $host . '/' . ltrim($s, '/');
    }
    $s = str_replace(' ', '%20', $s);
    if (!filter_var($s, FILTER_VALIDATE_URL))
        return '';
    return $s;
}

function push_b64u(string $s): string
{
    return rtrim(strtr(base64_encode($s), '+/', '-_'), '=');
}

/** OAuth access token, cached in a temp file for ~50 min. */
function push_access_token(array $sa): ?string
{
    $cache = sys_get_temp_dir() . '/fcm_at_' . md5($sa['client_email']) . '.json';
    if (is_file($cache)) {
        $c = json_decode((string) @file_get_contents($cache), true);
        if (!empty($c['token']) && ($c['exp'] ?? 0) > time() + 60)
            return $c['token'];
    }

    $now = time();
    $h = push_b64u(json_encode(['alg' => 'RS256', 'typ' => 'JWT']));
    $p = push_b64u(json_encode([
        'iss' => $sa['client_email'],
        'scope' => 'https://www.googleapis.com/auth/firebase.messaging',
        'aud' => 'https://oauth2.googleapis.com/token',
        'iat' => $now,
        'exp' => $now + 3600,
    ]));
    if (!openssl_sign("$h.$p", $sig, $sa['private_key'], 'sha256WithRSAEncryption'))
        return null;
    $jwt = "$h.$p." . push_b64u($sig);

    $ch = curl_init('https://oauth2.googleapis.com/token');
    curl_setopt_array($ch, [
        CURLOPT_POST => true,
        CURLOPT_POSTFIELDS => http_build_query([
            'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
            'assertion' => $jwt,
        ]),
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT => 15,
    ]);
    $res = json_decode((string) curl_exec($ch), true);
    curl_close($ch);
    if (empty($res['access_token']))
        return null;

    @file_put_contents($cache, json_encode([
        'token' => $res['access_token'],
        'exp' => $now + (int) ($res['expires_in'] ?? 3600) - 120,
    ]), LOCK_EX);
    @chmod($cache, 0600);
    return $res['access_token'];
}

/**
 * Core token-list sender used by send_push() and send_push_users().
 * Reuses OAuth token and cURL handle across all target devices.
 */
function send_push_tokens(mysqli $db, array $tokens, string $title, string $body, array $data = []): int
{
    $tokens = array_values(array_unique(array_filter(array_map('strval', $tokens), static fn($t) => $t !== '')));
    if (!$tokens)
        return 0;

    try {
        $keyFile = push_key_path();
        if (!$keyFile) {
            error_log('[push] service account json not found');
            return 0;
        }
        $sa = json_decode((string) file_get_contents($keyFile), true);
        if (empty($sa['private_key']) || empty($sa['project_id']))
            return 0;

        $at = push_access_token($sa);
        if (!$at) {
            error_log('[push] oauth failed');
            return 0;
        }

        // FCM data values must be strings
        $dataStr = [];
        foreach ($data as $k => $v)
            $dataStr[(string) $k] = (string) $v;
        $dataStr['click_action'] = 'FLUTTER_NOTIFICATION_CLICK';

        // optional big picture (public https url, <1MB)
        $image = push_normalize_image_url(isset($data['image']) ? (string) $data['image'] : '');
        unset($dataStr['image']);
        $notif = ['title' => $title, 'body' => $body];
        if ($image !== '') {
            $notif['image'] = $image;
            $dataStr['image'] = $image;
        }

        $url = 'https://fcm.googleapis.com/v1/projects/' . $sa['project_id'] . '/messages:send';
        $sent = 0;

        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_POST => true,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_HTTPHEADER => [
                'Authorization: Bearer ' . $at,
                'Content-Type: application/json',
            ],
            CURLOPT_TIMEOUT => 10,
        ]);

        foreach ($tokens as $t) {
            $payload = [
                'message' => [
                    'token' => $t,
                    'notification' => $notif,
                    'data' => $dataStr,
                    'android' => [
                        'priority' => 'HIGH',
                        'notification' => [
                            'channel_id' => 'ozie_default',
                            'sound' => 'default',
                            'default_sound' => true,
                            'default_vibrate_timings' => true,
                            'notification_priority' => 'PRIORITY_HIGH',
                            'visibility' => 'PUBLIC',
                        ],
                    ],
                    'apns' => [
                        'headers' => ['apns-priority' => '10'],
                        'payload' => ['aps' => ['sound' => 'default', 'mutable-content' => 1]],
                    ],
                ]
            ];

            curl_setopt($ch, CURLOPT_POSTFIELDS, json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE));
            $res = (string) curl_exec($ch);
            $http = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);

            if ($http === 200) {
                $sent++;
                continue;
            }

            // Dead token -> delete from DB
            if ($http === 404 || $http === 400) {
                $j = json_decode($res, true);
                $status = $j['error']['status'] ?? '';
                $code = $j['error']['details'][0]['errorCode'] ?? '';
                if ($status === 'NOT_FOUND' || $code === 'UNREGISTERED') {
                    $d = $db->prepare("DELETE FROM device_tokens WHERE token = ?");
                    if ($d) {
                        $d->bind_param('s', $t);
                        $d->execute();
                        $d->close();
                    }
                    continue;
                }
            }
            error_log("[push] fcm $http: $res");
        }
        curl_close($ch);
        return $sent;
    } catch (\Throwable $e) {
        error_log('[push] ' . $e->getMessage());
        return 0;
    }
}

/**
 * Send push to all devices of multiple specific users in a single batch.
 */
function send_push_users(mysqli $db, array $userIds, string $title, string $body, array $data = []): int
{
    try {
        $ids = array_values(array_unique(array_filter(array_map('intval', $userIds), static fn($id) => $id > 0)));
        if (!$ids)
            return 0;
        $in = implode(',', $ids);
        $tokens = [];
        $r = $db->query("SELECT token FROM device_tokens WHERE user_id IN ($in)");
        while ($r && ($row = $r->fetch_assoc()))
            $tokens[] = $row['token'];
        return send_push_tokens($db, $tokens, $title, $body, $data);
    } catch (\Throwable $e) {
        error_log('[push] ' . $e->getMessage());
        return 0;
    }
}

/**
 * Send push to all devices of a user.
 * $userId = 0 -> broadcast: $audienceType null = every device,
 *                otherwise only users whose users.user_type = $audienceType.
 * Returns number of successful sends.
 */
function send_push(mysqli $db, int $userId, string $title, string $body, array $data = [], ?string $audienceType = null): int
{
    try {
        // tokens
        $tokens = [];
        if ($userId > 0) {
            $st = $db->prepare("SELECT token FROM device_tokens WHERE user_id = ?");
            $st->bind_param('i', $userId);
            $st->execute();
            $r = $st->get_result();
            while ($row = $r->fetch_assoc())
                $tokens[] = $row['token'];
            $st->close();
        } elseif ($audienceType !== null && $audienceType !== '') {
            $at2 = strtolower($audienceType);
            $st = $db->prepare("SELECT d.token FROM device_tokens d JOIN users u ON u.id = d.user_id WHERE LOWER(u.user_type) = ?");
            $st->bind_param('s', $at2);
            $st->execute();
            $r = $st->get_result();
            while ($row = $r->fetch_assoc())
                $tokens[] = $row['token'];
            $st->close();
        } else {
            $r = $db->query("SELECT token FROM device_tokens");
            while ($r && ($row = $r->fetch_assoc()))
                $tokens[] = $row['token'];
        }
        return send_push_tokens($db, $tokens, $title, $body, $data);
    } catch (\Throwable $e) {
        error_log('[push] ' . $e->getMessage());
        return 0;
    }
}