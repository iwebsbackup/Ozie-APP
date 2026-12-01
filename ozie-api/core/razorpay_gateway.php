<?php
if (!defined('OZIE_API')) fail('Direct access is not permitted.', 403);

/** Read Razorpay credentials from the private ozie-api/config.php file. */
function ozie_razorpay_config(): array
{
    $cfg = config('razorpay', []);
    if (!is_array($cfg)) $cfg = [];
    $keyId = trim((string)($cfg['key_id'] ?? ''));
    $keySecret = trim((string)($cfg['key_secret'] ?? ''));
    $currency = strtoupper(trim((string)($cfg['currency'] ?? 'INR')));
    $enabled = filter_var($cfg['enabled'] ?? false, FILTER_VALIDATE_BOOLEAN);

    if (!$enabled || $keyId === '' || $keySecret === '') {
        fail('Online payment is not configured. Add Razorpay credentials to the private API config.', 503, [
            'payment_gateway' => 'razorpay_not_configured',
            'required_config' => 'razorpay.enabled, razorpay.key_id and razorpay.key_secret',
        ]);
    }
    if (!preg_match('/^rzp_(test|live)_/', $keyId)) {
        fail('Razorpay key configuration is invalid.', 503, ['payment_gateway' => 'invalid_key_id']);
    }
    if ($currency !== 'INR') {
        fail('Only INR currency is currently supported.', 503, ['payment_gateway' => 'unsupported_currency']);
    }
    return ['key_id' => $keyId, 'key_secret' => $keySecret, 'currency' => $currency];
}

/** Make a server-to-server Razorpay API request. Never return the secret or raw gateway body to a client. */
function ozie_razorpay_request(string $method, string $path, array $payload = []): array
{
    $cfg = ozie_razorpay_config();
    if (!function_exists('curl_init')) {
        fail('Payment service is unavailable on this server (cURL extension missing).', 503, ['payment_gateway' => 'curl_missing']);
    }

    $url = 'https://api.razorpay.com/v1/' . ltrim($path, '/');
    $ch = curl_init($url);
    $headers = ['Accept: application/json', 'Content-Type: application/json'];
    $opts = [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_HTTPAUTH => CURLAUTH_BASIC,
        CURLOPT_USERPWD => $cfg['key_id'] . ':' . $cfg['key_secret'],
        CURLOPT_HTTPHEADER => $headers,
        CURLOPT_CONNECTTIMEOUT => 10,
        CURLOPT_TIMEOUT => 25,
        CURLOPT_SSL_VERIFYPEER => true,
        CURLOPT_SSL_VERIFYHOST => 2,
        CURLOPT_CUSTOMREQUEST => strtoupper($method),
    ];
    if (strtoupper($method) !== 'GET') {
        $opts[CURLOPT_POSTFIELDS] = json_encode($payload, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
    }
    curl_setopt_array($ch, $opts);
    $raw = curl_exec($ch);
    $curlError = curl_error($ch);
    $httpCode = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);

    if ($raw === false || $curlError !== '') {
        error_log('[ozie-api razorpay] cURL failure: ' . $curlError);
        fail('Unable to contact the payment gateway. Please retry.', 502, ['payment_gateway' => 'connection_failed']);
    }
    $decoded = json_decode((string)$raw, true);
    if (!is_array($decoded)) {
        error_log('[ozie-api razorpay] Non-JSON gateway response; HTTP ' . $httpCode);
        fail('Payment gateway returned an invalid response.', 502, ['payment_gateway' => 'invalid_response']);
    }
    if ($httpCode < 200 || $httpCode >= 300) {
        $gatewayCode = (string)($decoded['error']['code'] ?? 'gateway_error');
        $gatewayDescription = (string)($decoded['error']['description'] ?? 'Request rejected');
        error_log('[ozie-api razorpay] HTTP ' . $httpCode . ' ' . $gatewayCode . ': ' . $gatewayDescription);
        fail('Payment gateway could not process the request.', 502, [
            'payment_gateway' => $gatewayCode,
            'http_status' => $httpCode,
        ]);
    }
    return $decoded;
}

function ozie_razorpay_verify_signature(string $gatewayOrderId, string $paymentId, string $signature): bool
{
    $cfg = ozie_razorpay_config();
    $expected = hash_hmac('sha256', $gatewayOrderId . '|' . $paymentId, $cfg['key_secret']);
    return hash_equals($expected, strtolower(trim($signature)));
}
