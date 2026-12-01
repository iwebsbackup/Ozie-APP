<?php
if (!defined('OZIE_API')) { http_response_code(403); exit; }

/** Returns delivery boy row or fails 401. Uses Bearer token from login. */
function require_delivery_boy(): array
{
    $raw = bearer_token();
    if ($raw === '') fail('Authentication required.', 401);

    $db   = db();
    $hash = hash('sha256', $raw);
    $st = $db->prepare(
        "SELECT b.id, b.distributor_id, b.name, b.mobile, b.is_active
         FROM Distributor_test_delivery_tokens t
         JOIN Distributor_test_delivery_boys b ON b.id = t.delivery_boy_id
         WHERE t.token_hash = ? AND t.expires_at > NOW() LIMIT 1"
    );
    $st->bind_param('s', $hash);
    $st->execute();
    $boy = $st->get_result()->fetch_assoc();
    $st->close();

    if (!$boy) fail('Session expired. Please login again.', 401);
    if ((int)$boy['is_active'] !== 1) fail('Account inactive.', 403);
    return $boy;
}
