<?php
/**
 * Ozie API — Salesman Online / Offline toggle
 * Endpoint: POST /v1/salesman/status      Body: { "online": true | false }
 *
 * The web "View Reports" live map reads this table, so the salesman turns
 * online / offline there at once (not only after GPS pings stop for 2 min).
 */
if (!defined('OZIE_API')) {
    http_response_code(403);
    exit('Direct access not permitted.');
}

$user = require_auth();
$db = db();
$uid = (int) $user['id'];

$isSalesman = strtolower((string) ($user['user_type'] ?? '')) === 'salesman';
if (!$isSalesman) {
    $chk = $db->prepare("SELECT id FROM salesman WHERE user_id = ? LIMIT 1");
    $chk->bind_param('i', $uid);
    $chk->execute();
    $isSalesman = (bool) $chk->get_result()->fetch_assoc();
    $chk->close();
}
if (!$isSalesman)
    fail('Only salesman accounts can set status.', 403);

$body = json_body();
$online = filter_var($body['online'] ?? false, FILTER_VALIDATE_BOOLEAN) ? 1 : 0;
$now = time();

// self-creating, so no manual SQL step is needed (same DDL is in sql/salesman_presence.sql)
$db->query("CREATE TABLE IF NOT EXISTS salesman_presence (
    user_id    INT        NOT NULL PRIMARY KEY,
    is_online  TINYINT(1) NOT NULL DEFAULT 0,
    updated_ts INT        NOT NULL,
    last_seen_ts INT      NULL
) ENGINE=InnoDB");
try {   // table made by the first version has no last_seen_ts -> add once (error = already there)
    $db->query("ALTER TABLE salesman_presence ADD COLUMN last_seen_ts INT NULL");
} catch (\Throwable $e) { /* exists */
}

$st = $db->prepare(
    "INSERT INTO salesman_presence (user_id, is_online, updated_ts) VALUES (?, ?, ?)
     ON DUPLICATE KEY UPDATE is_online = VALUES(is_online), updated_ts = VALUES(updated_ts)"
);
$st->bind_param('iii', $uid, $online, $now);
$st->execute();
$st->close();

ok(['online' => (bool) $online], $online ? 'Salesman online.' : 'Salesman offline.');