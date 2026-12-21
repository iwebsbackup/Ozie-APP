<?php
if (!defined('OZIE_API')) {
    http_response_code(403);
    exit;
}

$user = require_auth();
$userId = (int) $user['id'];

require_fields(['token']);
$token = input_str('token');
$platform = substr(input_str('platform', ''), 0, 10);
$action = strtolower(input_str('action', 'save'));

if (strlen($token) > 255)
    fail('Invalid token.', 422);

$db = db();
$db->query("CREATE TABLE IF NOT EXISTS device_tokens (
  id INT AUTO_INCREMENT PRIMARY KEY,
  user_id INT NOT NULL,
  token VARCHAR(255) NOT NULL,
  platform VARCHAR(10) DEFAULT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_token (token),
  KEY idx_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");

if ($action === 'delete') {
    $st = $db->prepare("DELETE FROM device_tokens WHERE token = ? AND user_id = ?");
    $st->bind_param('si', $token, $userId);
    $st->execute();
    $st->close();
    ok(null, 'Token removed.');
}

$st = $db->prepare("INSERT INTO device_tokens (user_id, token, platform) VALUES (?, ?, ?)
                    ON DUPLICATE KEY UPDATE user_id = VALUES(user_id), platform = VALUES(platform)");
$st->bind_param('iss', $userId, $token, $platform);
$st->execute();
$st->close();
ok(null, 'Token saved.');