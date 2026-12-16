<?php
/**
 * Shared OpenAI API key loader & Voice-Order AI helpers for ozie-api.
 */
if (!defined('OZIE_API')) {
    http_response_code(403);
    exit('Direct access not permitted.');
}

function ozie_load_openai_key(): string
{
    if (defined('OPENAI_API_KEY') && trim((string) OPENAI_API_KEY) !== '') {
        $key = trim((string) OPENAI_API_KEY);
        if (!defined('OZIE_OPENAI_API_KEY')) {
            define('OZIE_OPENAI_API_KEY', $key);
        }
        return $key;
    }
    if (defined('OZIE_OPENAI_API_KEY') && trim((string) OZIE_OPENAI_API_KEY) !== '') {
        $key = trim((string) OZIE_OPENAI_API_KEY);
        define('OPENAI_API_KEY', $key);
        return $key;
    }

    $docRoot = rtrim((string) ($_SERVER['DOCUMENT_ROOT'] ?? ''), '/\\');
    $candidates = [
        '/var/www/ce53788d-8383-418a-b029-e9478ccb4ced/openai_config.php',
    ];
    $dir = __DIR__;
    for ($i = 0; $i < 8; $i++) {
        $candidates[] = $dir . DIRECTORY_SEPARATOR . 'openai_config.php';
        $candidates[] = $dir . DIRECTORY_SEPARATOR . 'secrets' . DIRECTORY_SEPARATOR . 'openai_config.php';
        $parent = dirname($dir);
        if ($parent === $dir) {
            break;
        }
        $dir = $parent;
    }
    if ($docRoot !== '') {
        $d = $docRoot;
        for ($i = 0; $i < 4; $i++) {
            $candidates[] = $d . DIRECTORY_SEPARATOR . 'openai_config.php';
            $parent = dirname($d);
            if ($parent === $d) {
                break;
            }
            $d = $parent;
        }
    }
    foreach (array_unique($candidates) as $cfgFile) {
        $real = @realpath($cfgFile);
        $path = $real !== false ? $real : $cfgFile;
        if (!@is_file($path) || !@is_readable($path)) {
            continue;
        }
        $ret = require_once $path;
        $key = '';
        if (defined('OPENAI_API_KEY') && trim((string) OPENAI_API_KEY) !== '') {
            $key = trim((string) OPENAI_API_KEY);
        } elseif (defined('OZIE_OPENAI_API_KEY') && trim((string) OZIE_OPENAI_API_KEY) !== '') {
            $key = trim((string) OZIE_OPENAI_API_KEY);
        } elseif (is_array($ret)) {
            $key = trim((string) ($ret['openai_api_key'] ?? $ret['OPENAI_API_KEY'] ?? $ret['api_key'] ?? ''));
        } elseif (is_string($ret) && trim($ret) !== '') {
            $key = trim($ret);
        } elseif (isset($openai_api_key) && is_string($openai_api_key) && trim($openai_api_key) !== '') {
            $key = trim($openai_api_key);
        } elseif (isset($OPENAI_API_KEY) && is_string($OPENAI_API_KEY) && trim($OPENAI_API_KEY) !== '') {
            $key = trim($OPENAI_API_KEY);
        }
        if ($key !== '') {
            if (!defined('OPENAI_API_KEY')) {
                define('OPENAI_API_KEY', $key);
            }
            if (!defined('OZIE_OPENAI_API_KEY')) {
                define('OZIE_OPENAI_API_KEY', $key);
            }
            return $key;
        }
    }

    $resolved = '';
    if (function_exists('config')) {
        $cfgKey = trim((string) config('openai_api_key', ''));
        if ($cfgKey !== '' && strcasecmp($cfgKey, 'CHANGE_ME') !== 0) {
            $resolved = $cfgKey;
        }
    }
    if ($resolved === '') {
        $envKey = trim((string) (getenv('OPENAI_API_KEY') ?: ''));
        if ($envKey !== '') {
            $resolved = $envKey;
        }
    }

    if ($resolved !== '') {
        if (!defined('OPENAI_API_KEY')) {
            define('OPENAI_API_KEY', $resolved);
        }
        if (!defined('OZIE_OPENAI_API_KEY')) {
            define('OZIE_OPENAI_API_KEY', $resolved);
        }
    }
    return $resolved;
}

function ozie_require_openai_key(
    string $message = 'OpenAI is not configured on the server.',
    int $code = 500
): string {
    $key = ozie_load_openai_key();
    if ($key === '') {
        error_log('[ozie-api] OpenAI key not configured in openai_config.php, config.php, or OPENAI_API_KEY env.');
        fail($message, $code);
    }
    return $key;
}

function ozie_voice_decode_audio_input(array $input): ?array
{
    $audioFile = $_FILES['audio'] ?? null;
    if ($audioFile && ($audioFile['error'] ?? UPLOAD_ERR_NO_FILE) === UPLOAD_ERR_OK && is_file((string) ($audioFile['tmp_name'] ?? ''))) {
        return ['file' => $audioFile, 'temp_path' => null];
    }

    if (empty($input['audio_base64'])) {
        return null;
    }

    $rawAudio = (string) $input['audio_base64'];
    $mime = 'audio/mp4';
    if (preg_match('/^data:(audio\/[a-zA-Z0-9\-\_\.\+]+);base64,/i', $rawAudio, $m)) {
        $mime = strtolower($m[1]);
        $rawAudio = substr($rawAudio, strpos($rawAudio, ',') + 1);
    }
    $binary = base64_decode($rawAudio, true);
    if ($binary === false || strlen($binary) === 0) {
        $binary = base64_decode($rawAudio);
    }
    if ($binary === false || strlen($binary) === 0) {
        return null;
    }

    $ext = 'mp4';
    if (str_contains($mime, 'wav')) $ext = 'wav';
    elseif (str_contains($mime, 'ogg') || str_contains($mime, 'opus')) $ext = 'ogg';
    elseif (str_contains($mime, 'mp3') || str_contains($mime, 'mpeg')) $ext = 'mp3';
    elseif (str_contains($mime, 'webm')) $ext = 'webm';
    elseif (str_contains($mime, 'm4a')) $ext = 'm4a';
    elseif (str_contains($mime, 'flac')) $ext = 'flac';
    elseif (str_contains($mime, 'mp4') || str_contains($mime, 'aac')) $ext = 'mp4';

    $tmpBase = tempnam(sys_get_temp_dir(), 'voice_');
    if ($tmpBase === false) {
        throw new RuntimeException('Unable to allocate temporary audio file.');
    }
    $tempAudioPath = $tmpBase . '.' . $ext;
    @unlink($tmpBase);
    file_put_contents($tempAudioPath, $binary);

    return [
        'file' => [
            'name' => 'voice-order.' . $ext,
            'type' => $mime,
            'tmp_name' => $tempAudioPath,
            'error' => UPLOAD_ERR_OK,
            'size' => strlen($binary),
        ],
        'temp_path' => $tempAudioPath,
    ];
}

function ozie_openai_transcribe_audio(array $audioFile, string $apiKey): string
{
    if (!function_exists('curl_init')) {
        throw new RuntimeException('PHP cURL extension is required for voice transcription.');
    }
    $tmpPath = (string) ($audioFile['tmp_name'] ?? '');
    if ($tmpPath === '' || !is_file($tmpPath)) {
        throw new InvalidArgumentException('Uploaded audio file could not be read.');
    }

    $fileName = (string) ($audioFile['name'] ?? 'voice-order.mp4');
    $mimeType = (string) ($audioFile['type'] ?? 'audio/mp4');
    $cfile = new CURLFile($tmpPath, $mimeType, $fileName);

    $postFields = [
        'file' => $cfile,
        'model' => 'whisper-1',
        'prompt' => 'Indian liquor, beverages, grocery, FMCG order in Hindi, Hinglish, or English with brand names, bottle sizes like 750ml, 375ml, 180ml, case, peti, quantity, retailer shop name, and payment mode like Credit, Cash, Cash on Delivery, Online.',
    ];

    $ch = curl_init('https://api.openai.com/v1/audio/transcriptions');
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_POST => true,
        CURLOPT_HTTPHEADER => [
            'Authorization: Bearer ' . $apiKey,
        ],
        CURLOPT_POSTFIELDS => $postFields,
        CURLOPT_TIMEOUT => 90,
        CURLOPT_CONNECTTIMEOUT => 15,
    ]);
    $raw = curl_exec($ch);
    $httpCode = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    $curlErr = curl_error($ch);
    curl_close($ch);

    if ($curlErr !== '') {
        throw new RuntimeException('OpenAI Whisper connection error: ' . $curlErr);
    }
    $decoded = json_decode((string) $raw, true);
    if ($httpCode < 200 || $httpCode >= 300) {
        $errMsg = is_array($decoded) ? ($decoded['error']['message'] ?? '') : '';
        throw new RuntimeException($errMsg !== '' ? $errMsg : ('OpenAI Whisper failed (HTTP ' . $httpCode . ').'));
    }
    $text = trim((string) ($decoded['text'] ?? ''));
    if ($text === '') {
        throw new InvalidArgumentException("Couldn't hear any speech in the recording. Please try again.");
    }
    return $text;
}

function ozie_openai_extract_voice_order(
    string $transcript,
    array $catalog,
    string $apiKey,
    array $retailers = []
): array {
    if (!function_exists('curl_init')) {
        throw new RuntimeException('PHP cURL extension is required for AI extraction.');
    }

    $compactCatalog = array_map(static function (array $p): array {
        return [
            'id' => (int) $p['id'],
            'name' => (string) $p['name'],
            'brand' => (string) ($p['brand'] ?? ''),
            'unit_size' => (string) ($p['unit_size'] ?? ''),
            'packing_type' => (string) ($p['packing_type'] ?? ''),
            'price' => (float) ($p['price'] ?? 0),
        ];
    }, array_slice($catalog, 0, 250));

    $compactRetailers = array_map(static function (array $r): array {
        return [
            'retailer_id' => (int) ($r['retailer_id'] ?? $r['id'] ?? 0),
            'shop_name' => (string) ($r['shop_name'] ?? ''),
            'owner_name' => (string) ($r['owner_name'] ?? $r['license_vendor_name'] ?? $r['name'] ?? ''),
            'city' => (string) ($r['city'] ?? ''),
        ];
    }, array_slice($retailers, 0, 120));

    $systemPrompt = "You are Ozie's B2B Voice Order AI extraction engine for Indian salesmen and retailers.\n"
        . "Users speak Hindi, Hinglish, or English (e.g., 'Sharma Kirana ke liye 5 peti Royal Stag 750ml aur 2 case Imperial Blue credit pe').\n"
        . "Tasks:\n"
        . "1. Convert the transcript into clean readable Hinglish/English in 'hinglish_transcript'.\n"
        . "2. Extract every ordered product line in 'items': match to the best 'product_id' from the catalog using name, brand, and unit_size (handle phonetic spellings like 'peti'/'case' = cases, 'quarter'/'180', 'half'/'375', 'full'/'khamba'/'750'). If no catalog item matches, set product_id to null and preserve spoken_name.\n"
        . "3. If a retailer/shop list is provided and the speaker mentioned a shop/outlet, return matching 'retailer_id' and 'retailer_name' (otherwise null / '').\n"
        . "4. If a payment method is spoken (Credit, Cash on Delivery / COD, Cash, Online), normalize it to one of: 'Credit', 'Cash on Delivery', 'Cash', 'Online' (otherwise '').\n"
        . "5. Put delivery instructions/remarks in 'order_notes'.\n"
        . "Return ONLY valid JSON with keys: hinglish_transcript, retailer_id, retailer_name, payment_method, order_notes, items (array of {product_id, spoken_name, quantity}).";

    $userContent = json_encode([
        'transcript' => $transcript,
        'retailers' => $compactRetailers,
        'catalog' => $compactCatalog,
    ], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);

    $payload = [
        'model' => 'gpt-4o-mini',
        'temperature' => 0.1,
        'response_format' => ['type' => 'json_object'],
        'messages' => [
            ['role' => 'system', 'content' => $systemPrompt],
            ['role' => 'user', 'content' => $userContent],
        ],
    ];

    $ch = curl_init('https://api.openai.com/v1/chat/completions');
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_POST => true,
        CURLOPT_HTTPHEADER => [
            'Content-Type: application/json',
            'Authorization: Bearer ' . $apiKey,
        ],
        CURLOPT_POSTFIELDS => json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES),
        CURLOPT_TIMEOUT => 60,
        CURLOPT_CONNECTTIMEOUT => 15,
    ]);
    $raw = curl_exec($ch);
    $httpCode = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    $curlErr = curl_error($ch);
    curl_close($ch);

    if ($curlErr !== '') {
        throw new RuntimeException('OpenAI Chat connection error: ' . $curlErr);
    }
    $decoded = json_decode((string) $raw, true);
    if ($httpCode < 200 || $httpCode >= 300) {
        $errMsg = is_array($decoded) ? ($decoded['error']['message'] ?? '') : '';
        throw new RuntimeException($errMsg !== '' ? $errMsg : ('OpenAI extraction failed (HTTP ' . $httpCode . ').'));
    }

    $content = (string) ($decoded['choices'][0]['message']['content'] ?? '');
    $parsed = json_decode($content, true);
    if (!is_array($parsed)) {
        return [
            'hinglish_transcript' => $transcript,
            'retailer_id' => 0,
            'retailer_name' => '',
            'payment_method' => '',
            'order_notes' => '',
            'items' => [],
        ];
    }

    return [
        'hinglish_transcript' => trim((string) ($parsed['hinglish_transcript'] ?? '')) ?: $transcript,
        'retailer_id' => (int) ($parsed['retailer_id'] ?? 0),
        'retailer_name' => trim((string) ($parsed['retailer_name'] ?? '')),
        'payment_method' => trim((string) ($parsed['payment_method'] ?? '')),
        'order_notes' => trim((string) ($parsed['order_notes'] ?? '')),
        'items' => is_array($parsed['items'] ?? null) ? $parsed['items'] : [],
    ];
}
