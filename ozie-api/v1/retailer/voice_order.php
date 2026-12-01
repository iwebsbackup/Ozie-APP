<?php
/**
 * Ozie API — Retailer AI Voice to Order
 * Endpoint:
 *   POST /v1/retailer/voice-order (Actions: process_audio, process_text, preview, search_products, confirm)
 *   GET  /v1/retailer/voice-order (Search products or catalog voice preview)
 *
 * Auth: Bearer Token (Retailer)
 */

if (!defined('OZIE_API')) {
    http_response_code(403);
    exit('Direct access not permitted.');
}

// ── 0. Response Helpers ─────────────────────────────────────
if (!function_exists('ok')) {
    function ok($data = null, $message = 'OK', $code = 200)
    {
        http_response_code($code);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode([
            'success' => true,
            'message' => $message,
            'data' => $data,
            'errors' => null
        ], JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
        exit;
    }
}

if (!function_exists('fail')) {
    function fail($message = 'Error', $code = 400, $errors = null)
    {
        http_response_code($code);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode([
            'success' => false,
            'message' => $message,
            'data' => null,
            'errors' => $errors
        ], JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
        exit;
    }
}

// ── 1. Database Connection ─────────────────────────────────
$conn = null;
if (function_exists('db')) {
    try {
        $conn = db();
    } catch (\Throwable $e) {
    }
}
if (!$conn && isset($GLOBALS['conn'])) {
    $conn = $GLOBALS['conn'];
}
if (!$conn) {
    $siteRootDb = dirname(__DIR__, 3) . '/db.php';
    if (file_exists($siteRootDb)) {
        @include_once $siteRootDb;
        $conn = $conn ?? ($con ?? null);
    }
}
if (!$conn) {
    fail('Database connection unavailable.', 500);
}

// ── 2. Authentication & Scope ──────────────────────────────
$user = require_auth();
if (is_object($user)) {
    $user = (array) $user;
}

$userId = (int) ($user['id'] ?? $user['user_id'] ?? $user['uid'] ?? 0);
$userType = strtolower(trim($user['user_type'] ?? $user['role'] ?? $user['type'] ?? ''));

if ($userId <= 0) {
    fail('Authentication required.', 401);
}

// Check retailer access
if ($userType !== 'retailer') {
    $st = $conn->prepare("SELECT id, user_id FROM retailer WHERE user_id = ? OR id = ? LIMIT 1");
    $st->bind_param('ii', $userId, $userId);
    $st->execute();
    $retCheck = $st->get_result()->fetch_assoc();
    $st->close();
    if ($retCheck) {
        $userType = 'retailer';
        if (!empty($retCheck['user_id'])) {
            $userId = (int) $retCheck['user_id'];
        }
    } else {
        fail('Only retailers can access Voice Order API.', 403);
    }
}

// Ensure session exists for cart-lifecycle and cart quantities
if (session_status() === PHP_SESSION_NONE) {
    @session_start();
}
$_SESSION['user_id'] = $userId;
$_SESSION['user_type'] = 'retailer';

// ── 3. Load OpenAI Key (private config, outside public_html) ─
// Config file defines OPENAI_API_KEY. Load it BEFORE anything else defines the constant.
$openaiConfigCandidates = [
    '/var/www/ce53788d-8383-418a-b029-e9478ccb4ced/openai_config.php',
    dirname(__DIR__, 4) . '/openai_config.php',
    dirname(__DIR__, 3) . '/openai_config.php',
];
foreach ($openaiConfigCandidates as $cfgFile) {
    if (is_file($cfgFile)) {
        require_once $cfgFile;
        break;
    }
}
if (!defined('OPENAI_API_KEY') || trim((string) OPENAI_API_KEY) === '') {
    $envKey = getenv('OPENAI_API_KEY');
    if ($envKey) {
        define('OPENAI_API_KEY', $envKey);
    } else {
        error_log('[Voice Order] OpenAI key not found. Tried: ' . implode(', ', $openaiConfigCandidates));
        fail('OpenAI is not configured on the server.', 500);
    }
}
// Some service code reads the OZIE_ name; keep both on the same key.
if (!defined('OZIE_OPENAI_API_KEY')) {
    define('OZIE_OPENAI_API_KEY', OPENAI_API_KEY);
}

$siteRoot = dirname(__DIR__, 3);
$serviceFile = $siteRoot . '/voice-order/service.php';
if (!file_exists($serviceFile)) {
    fail('Voice Order service module not found.', 500);
}
require_once $serviceFile;

// ── 4. Input Parser (JSON Body + Form Data + Query) ─────────
$input = $_POST;
$rawBody = file_get_contents('php://input');
if (!empty($rawBody)) {
    $json = json_decode($rawBody, true);
    if (is_array($json)) {
        $input = array_merge($input, $json);
    }
}

$action = strtolower(trim($input['action'] ?? ($_GET['action'] ?? '')));

// ── 5. Actions Execution ────────────────────────────────────
try {
    // ──────── ACTION 1: PROCESS AUDIO (Transcribe + Match Catalog) ────────
    if ($action === 'process_audio') {
        $audioFile = $_FILES['audio'] ?? null;
        $tempAudioPath = null;

        // Support Base64 audio if passed in JSON body
        if (!$audioFile && !empty($input['audio_base64'])) {
            $rawAudio = (string) $input['audio_base64'];
            $mime = 'audio/webm';
            if (preg_match('/^data:(audio\/[a-zA-Z0-9\-\_\.]+);base64,/', $rawAudio, $m)) {
                $mime = $m[1];
                $rawAudio = substr($rawAudio, strpos($rawAudio, ',') + 1);
            }
            $binary = base64_decode($rawAudio);
            if ($binary !== false && strlen($binary) > 0) {
                $ext = 'webm';
                if (str_contains($mime, 'wav'))
                    $ext = 'wav';
                if (str_contains($mime, 'ogg'))
                    $ext = 'ogg';
                if (str_contains($mime, 'mp3'))
                    $ext = 'mp3';
                if (str_contains($mime, 'mp4'))
                    $ext = 'mp4';

                $tempAudioPath = tempnam(sys_get_temp_dir(), 'voice_') . '.' . $ext;
                file_put_contents($tempAudioPath, $binary);
                $audioFile = [
                    'name' => 'voice-order.' . $ext,
                    'type' => $mime,
                    'tmp_name' => $tempAudioPath,
                    'error' => UPLOAD_ERR_OK,
                    'size' => strlen($binary),
                ];
            }
        }

        if (!$audioFile || ($audioFile['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
            fail('No valid audio file or base64 audio data provided.', 422);
        }

        try {
            $transcript = voice_order_transcribe($audioFile);
        } finally {
            if ($tempAudioPath && file_exists($tempAudioPath)) {
                @unlink($tempAudioPath);
            }
        }

        $extracted = voice_order_extract($transcript, voice_order_catalog($conn, false));
        foreach ($extracted['items'] as &$item) {
            $item['spoken_name'] = voice_order_to_hinglish((string) ($item['spoken_name'] ?? ''));
        }
        unset($item);

        $draft = voice_order_preview($conn, $userId, $extracted['items']);
        $draft['transcript'] = trim((string) ($extracted['hinglish_transcript'] ?? '')) ?: voice_order_to_hinglish($transcript);
        $draft['order_notes'] = (string) ($extracted['order_notes'] ?? '');
        $_SESSION['voice_order_draft'] = $draft;

        ok([
            'transcript' => $draft['transcript'],
            'order_notes' => $draft['order_notes'],
            'draft' => $draft
        ], 'Voice order transcribed and processed successfully.');
    }

    // ──────── ACTION 2: PROCESS TEXT (Hinglish/English Text Order) ────────
    if ($action === 'process_text') {
        $transcript = trim((string) ($input['transcript'] ?? ($input['text'] ?? ($input['prompt'] ?? ''))));
        if ($transcript === '' || mb_strlen($transcript) > 3000) {
            fail('The order text must contain between 1 and 3,000 characters.', 422);
        }

        $extracted = voice_order_extract($transcript, voice_order_catalog($conn, false));
        foreach ($extracted['items'] as &$item) {
            $item['spoken_name'] = voice_order_to_hinglish((string) ($item['spoken_name'] ?? ''));
        }
        unset($item);

        $draft = voice_order_preview($conn, $userId, $extracted['items']);
        $draft['transcript'] = trim((string) ($extracted['hinglish_transcript'] ?? '')) ?: voice_order_to_hinglish($transcript);
        $draft['order_notes'] = (string) ($extracted['order_notes'] ?? '');
        $_SESSION['voice_order_draft'] = $draft;

        ok([
            'transcript' => $draft['transcript'],
            'order_notes' => $draft['order_notes'],
            'draft' => $draft
        ], 'Order text extracted and processed successfully.');
    }

    // ──────── ACTION 3: PREVIEW (Recalculate with edited items/promo) ────────
    if ($action === 'preview') {
        $rawItems = $input['items'] ?? ($_SESSION['voice_order_draft']['items'] ?? []);
        if (is_string($rawItems)) {
            $rawItems = json_decode($rawItems, true);
        }
        if (!is_array($rawItems)) {
            fail('Invalid order items list.', 422);
        }

        $promoCode = trim((string) ($input['promo_code'] ?? ($input['coupon_code'] ?? '')));
        $transcript = (string) ($input['transcript'] ?? ($_SESSION['voice_order_draft']['transcript'] ?? ''));
        $orderNotes = (string) ($input['order_notes'] ?? ($_SESSION['voice_order_draft']['order_notes'] ?? ''));

        $draft = voice_order_preview($conn, $userId, $rawItems, $promoCode);
        $draft['transcript'] = $transcript;
        $draft['order_notes'] = $orderNotes;
        $_SESSION['voice_order_draft'] = $draft;

        ok([
            'draft' => $draft
        ], 'Order preview updated successfully.');
    }

    // ──────── ACTION 4: SEARCH PRODUCTS (Catalog auto-suggest) ────────
    if ($action === 'search_products' || ($action === '' && isset($_GET['query']))) {
        $query = trim((string) ($input['query'] ?? ($_GET['query'] ?? '')));
        $products = voice_order_search($conn, $query);

        ok([
            'query' => $query,
            'count' => count($products),
            'products' => $products
        ], 'Products loaded.');
    }

    // ──────── ACTION 5: CONFIRM (Save items directly to Retailer Cart) ────────
    if ($action === 'confirm') {
        $rawItems = $input['items'] ?? ($_SESSION['voice_order_draft']['items'] ?? []);
        if (is_string($rawItems)) {
            $rawItems = json_decode($rawItems, true);
        }
        if (!is_array($rawItems) || empty($rawItems)) {
            fail('No items provided to confirm.', 422);
        }

        $promoCode = trim((string) ($input['promo_code'] ?? ($input['coupon_code'] ?? '')));
        $coupon = voice_order_confirm($conn, $userId, $rawItems, $promoCode);

        // Fetch updated cart totals
        $cartTotals = [
            'items_count' => 0,
            'net_payable' => 0.0
        ];
        $stCart = $conn->prepare("SELECT COUNT(id) as cnt, SUM(product_quantity * price) as total FROM retailer_cart WHERE user_id = ?");
        $stCart->bind_param('i', $userId);
        $stCart->execute();
        $cRow = $stCart->get_result()->fetch_assoc();
        $stCart->close();
        if ($cRow) {
            $cartTotals['items_count'] = (int) ($cRow['cnt'] ?? 0);
            $cartTotals['net_payable'] = (float) ($cRow['total'] ?? 0.0);
        }

        ok([
            'coupon' => $coupon,
            'cart' => $cartTotals,
            'message' => ($coupon['message'] ?? 'The order was saved to your cart.') . ' Your Voice Order cart will remain active for 30 minutes.',
            'cart_route' => '/cart',
            'checkout_route' => '/checkout'
        ], 'Voice order confirmed and saved to cart successfully.');
    }

    // ──────── DEFAULT GET: CATALOG REFERENCE & STATUS ────────
    if ($_SERVER['REQUEST_METHOD'] === 'GET') {
        $catalog = voice_order_catalog($conn, true);
        $retailer = null;
        try {
            $retailer = voice_order_retailer($conn, $userId);
        } catch (\Throwable $e) {
        }

        ok([
            'available_products_count' => count($catalog),
            'supported_actions' => ['process_audio', 'process_text', 'preview', 'search_products', 'confirm'],
            'retailer' => $retailer,
            'audio_guidelines' => 'Upload multipart audio under field "audio" or pass "audio_base64" in JSON body.',
            'cart_route' => '/cart',
            'checkout_route' => '/checkout'
        ], 'Voice order module active and ready.');
    }

    fail('Unknown or missing voice order action. Supported actions: process_audio, process_text, preview, search_products, confirm.', 422);

} catch (InvalidArgumentException $e) {
    fail($e->getMessage(), 422);
} catch (\Throwable $e) {
    error_log('[Voice Order API Error] ' . $e->getMessage() . ' @ ' . $e->getFile() . ':' . $e->getLine());
    fail($e->getMessage() ?: 'The voice order could not be processed. Please try again.', 500);
}