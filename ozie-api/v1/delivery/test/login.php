<?php
/**
 * Ozie API — Delivery boy TEST login (name + mobile)
 * POST v1/delivery/test/login  { "name":"Ravi", "mobile":"9876543210" }
 * Returns Bearer token. No password (test only).
 */
if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }

$db     = db();
$name   = input_str('name');
$mobile = normalize_mobile_number(input_str('mobile'));
if ($name === '' || strlen($mobile) !== 10) fail('Name and valid 10 digit mobile required.', 422);

$st = $db->prepare("SELECT id, name, mobile, is_active FROM Distributor_test_delivery_boys WHERE mobile = ? LIMIT 1");
$st->bind_param('s', $mobile);
$st->execute();
$boy = $st->get_result()->fetch_assoc();
$st->close();

if (!$boy || mb_strtolower(trim($boy['name'])) !== mb_strtolower($name)) fail('Invalid name or mobile.', 401);
if ((int)$boy['is_active'] !== 1) fail('Account inactive.', 403);

$raw  = bin2hex(random_bytes(32));
$hash = hash('sha256', $raw);
$days = max(1, (int)config('token_ttl_days', 90));
$boyId = (int)$boy['id'];

$ins = $db->prepare("INSERT INTO Distributor_test_delivery_tokens (delivery_boy_id, token_hash, expires_at) VALUES (?, ?, DATE_ADD(NOW(), INTERVAL $days DAY))");
$ins->bind_param('is', $boyId, $hash);
$ins->execute();
$ins->close();

ok([
    'token'        => $raw,
    'token_type'   => 'Bearer',
    'delivery_boy' => ['id' => $boyId, 'name' => $boy['name'], 'mobile' => $boy['mobile']],
], 'Login successful.');
