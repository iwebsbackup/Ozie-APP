<?php
/**
 * Signed, time-limited invoice viewing links.
 *
 * The signing secret is taken from config.php when configured. For backward
 * compatibility with existing installations, the key is otherwise derived
 * from the private database connection settings (never returned to clients).
 */
if (!defined('OZIE_API')) {
    http_response_code(403);
    header('Content-Type: application/json; charset=utf-8');
    header('X-Content-Type-Options: nosniff');
    echo '{"success":false,"message":"Direct access is not permitted.","data":null,"errors":null}';
    exit;
}

if (!function_exists('ozie_invoice_link_key')) {
    function ozie_invoice_link_key(): string
    {
        $configuredSecret = trim((string) config('invoice_link_secret', ''));
        if (strlen($configuredSecret) >= 32 && stripos($configuredSecret, 'CHANGE_ME') === false) {
            return hash('sha256', $configuredSecret, true);
        }

        $db = config('db', []);
        if (!is_array($db) || empty($db['pass'])) {
            return '';
        }

        $material = json_encode([
            'host' => (string) ($db['host'] ?? ''),
            'user' => (string) ($db['user'] ?? ''),
            'pass' => (string) ($db['pass'] ?? ''),
            'name' => (string) ($db['name'] ?? ''),
        ], JSON_UNESCAPED_SLASHES);

        if (!is_string($material) || $material === '') {
            return '';
        }

        return hash('sha256', 'OZIE-INVOICE-LINK-V1|' . $material, true);
    }
}

if (!function_exists('ozie_invoice_link_signature')) {
    function ozie_invoice_link_signature(int $invoiceId, int $expires): string
    {
        $key = ozie_invoice_link_key();
        if ($key === '' || $invoiceId <= 0 || $expires <= 0) {
            return '';
        }

        return hash_hmac('sha256', $invoiceId . '|' . $expires, $key);
    }
}

if (!function_exists('ozie_invoice_signed_view_url')) {
    /** Create a signed browser URL; links are valid for seven days by default. */
    function ozie_invoice_signed_view_url(int $invoiceId, int $ttlSeconds = 604800): ?string
    {
        if ($invoiceId <= 0 || ozie_invoice_link_key() === '') {
            return null;
        }

        $host = (string) ($_SERVER['HTTP_HOST'] ?? '');
        if ($host === '' || !preg_match('/^[a-z0-9.-]+(?::[0-9]{1,5})?$/i', $host)) {
            return null;
        }

        $expires = time() + max(300, min($ttlSeconds, 604800));
        $signature = ozie_invoice_link_signature($invoiceId, $expires);
        if ($signature === '') {
            return null;
        }

        $isHttps = (!empty($_SERVER['HTTPS']) && strtolower((string) $_SERVER['HTTPS']) !== 'off');
        $scheme = $isHttps ? 'https' : 'http';
        $scriptName = str_replace('\\', '/', (string) ($_SERVER['SCRIPT_NAME'] ?? '/index.php'));
        $directory = rtrim(dirname($scriptName), '/.');
        $indexPath = ($directory === '' ? '' : $directory) . '/index.php';

        // Keep the route readable in the URL, matching the public API example.
        $query = 'route=retailer/invoice_view'
            . '&id=' . $invoiceId
            . '&expires=' . $expires
            . '&token=' . rawurlencode($signature);

        return $scheme . '://' . $host . $indexPath . '?' . $query;
    }
}

if (!function_exists('ozie_invoice_signed_link_is_valid')) {
    function ozie_invoice_signed_link_is_valid(int $invoiceId, int $expires, string $providedSignature): bool
    {
        if ($invoiceId <= 0 || $expires < time() || $expires > time() + 604800 + 300 || $providedSignature === '') {
            return false;
        }

        $expected = ozie_invoice_link_signature($invoiceId, $expires);
        return $expected !== '' && hash_equals($expected, $providedSignature);
    }
}
