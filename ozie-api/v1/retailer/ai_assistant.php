<?php
/**
 * Authenticated JSON bridge to the existing role-aware Ozie AI assistant.
 * The API's mysqli connection is injected into the legacy engine so the
 * assistant does not open a second independent database connection.
 */
if (!defined('OZIE_API')) {
    http_response_code(403);
    header('Content-Type: application/json; charset=utf-8');
    echo '{"success":false,"message":"Forbidden.","data":null,"errors":null}';
    exit;
}

$user = require_auth();
$method = strtoupper((string)($_SERVER['REQUEST_METHOD'] ?? 'GET'));

if ($method === 'GET') {
    ok([
        'endpoint' => 'v1/retailer/ai-assistant',
        'method' => 'POST',
        'content_type' => 'application/json',
        'required_fields' => ['message'],
    ], 'AI Assistant API is ready.');
}
if ($method !== 'POST') {
    header('Allow: GET, POST');
    fail('Method not allowed.', 405);
}

$body = json_body();
$message = trim((string)($body['message'] ?? $body['prompt'] ?? $body['question'] ?? ''));
$currentPage = trim((string)($body['current_page'] ?? $body['currentPage'] ?? $body['page'] ?? 'Dashboard'));
if ($message === '') fail('Message cannot be empty.', 422, ['message' => 'This field is required.']);
$length = function_exists('mb_strlen') ? mb_strlen($message, 'UTF-8') : strlen($message);
if ($length > 4000) fail('Message is too long. Maximum 4000 characters.', 422, ['message' => 'Maximum 4000 characters.']);
$currentPage = preg_replace('/[^a-zA-Z0-9 _.-]/', '', $currentPage);
if ($currentPage === '') $currentPage = 'Dashboard';
if (function_exists('mb_substr')) $currentPage = mb_substr($currentPage, 0, 100, 'UTF-8');
else $currentPage = substr($currentPage, 0, 100);

// Resolve site root from /public_html/ozie-api/v1/retailer.
$siteRoot = dirname(__DIR__, 3);
$assistantFile = $siteRoot . DIRECTORY_SEPARATOR . 'ai-assistant.php';
$privateConfig = dirname($siteRoot) . DIRECTORY_SEPARATOR . 'openai_config.php';
if (!is_file($assistantFile) || !is_readable($assistantFile)) {
    error_log('[ozie-api-ai] Assistant engine file missing or unreadable.');
    fail('AI Assistant is not installed on the server.', 503);
}
$privateConfigReal = realpath($privateConfig);
if ($privateConfigReal === false || !is_file($privateConfigReal) || !is_readable($privateConfigReal)) {
    error_log('[ozie-api-ai] Private OpenAI configuration missing or unreadable.');
    fail('AI Assistant is temporarily unavailable. Please contact the administrator.', 503);
}
require_once $privateConfigReal;
if (!defined('OPENAI_API_KEY') || trim((string)OPENAI_API_KEY) === '') {
    error_log('[ozie-api-ai] OPENAI_API_KEY is not configured in the private configuration file.');
    fail('AI Assistant is temporarily unavailable. Please contact the administrator.', 503);
}

// API authentication is authoritative. Never accept identity/role from request body.
if (session_status() !== PHP_SESSION_ACTIVE) session_start();
$_SESSION['user_id'] = (int)($user['id'] ?? 0);
$_SESSION['id'] = (int)($user['id'] ?? 0);
$_SESSION['name'] = (string)($user['name'] ?? 'User');
$_SESSION['username'] = (string)($user['name'] ?? 'User');
$_SESSION['user_type'] = strtolower(trim((string)($user['user_type'] ?? 'user')));
$_SESSION['email'] = (string)($user['email'] ?? '');
$_SESSION['mobile'] = (string)($user['mobile'] ?? '');

// Inject the authenticated API connection before loading the website assistant.
// The assistant runs in API mode and deliberately skips the website db.php include,
// preventing duplicate global function declarations.
$apiDb = db();
if (!($apiDb instanceof mysqli)) {
    error_log('[ozie-api-ai] API database connection is unavailable.');
    fail('AI Assistant is temporarily unavailable. Please try again.', 503);
}
$con = $apiDb;
$conn = $apiDb;
$GLOBALS['con'] = $apiDb;
$GLOBALS['conn'] = $apiDb;
if (!defined('OZIE_API_ASSISTANT_MODE')) define('OZIE_API_ASSISTANT_MODE', true);
$_SERVER['REQUEST_METHOD'] = 'POST';
$_SERVER['CONTENT_TYPE'] = 'application/x-www-form-urlencoded';
$_POST = [
    'action' => 'ask_gpt',
    'prompt' => $message,
    'current_page' => $currentPage,
];
$_REQUEST = $_POST;

// The assistant AJAX branch emits JSON and exits. Catch any throwable raised
// while loading the engine so the API still returns JSON and details stay in logs.
try {
    require $assistantFile;
} catch (Throwable $assistantError) {
    error_log('[ozie-api-ai] Assistant engine failure: ' . get_class($assistantError) . ': ' . $assistantError->getMessage() . ' @ ' . $assistantError->getFile() . ':' . $assistantError->getLine());
    fail('AI Assistant could not complete the request. Please try again.', 500, [
        'assistant' => 'Engine execution failed. Check the server PHP error log using the [ozie-api-ai] prefix.'
    ]);
}
fail('AI Assistant did not return a response.', 500);
