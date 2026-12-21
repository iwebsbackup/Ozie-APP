<?php
/**
 * Signed, time-limited invoice viewing links.
 * Invoice lookup/signing uses the business invoice number (e.g. INV-261117-6302),
 * never the database AUTO_INCREMENT primary key.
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

        return hash('sha256', 'OZIE-INVOICE-LINK-V2|' . $material, true);
    }
}

if (!function_exists('ozie_normalize_invoice_number')) {
    function ozie_normalize_invoice_number($invoiceNumber): string
    {
        if (!is_string($invoiceNumber) && !is_numeric($invoiceNumber)) {
            return '';
        }
        $invoiceNumber = trim((string) $invoiceNumber);
        if ($invoiceNumber === '' || strlen($invoiceNumber) > 100) {
            return '';
        }
        // Business invoice identifiers are URL-safe alphanumeric strings with common separators.
        if (!preg_match('/^[A-Za-z0-9][A-Za-z0-9._\\/-]{0,99}$/D', $invoiceNumber)) {
            return '';
        }
        return $invoiceNumber;
    }
}

if (!function_exists('ozie_invoice_link_signature')) {
    function ozie_invoice_link_signature(string $invoiceNumber, int $expires): string
    {
        $key = ozie_invoice_link_key();
        $invoiceNumber = ozie_normalize_invoice_number($invoiceNumber);
        if ($key === '' || $invoiceNumber === '' || $expires <= 0) {
            return '';
        }

        return hash_hmac('sha256', $invoiceNumber . '|' . $expires, $key);
    }
}

if (!function_exists('ozie_invoice_signed_view_url')) {
    /** Create a signed browser URL; links are valid for seven days by default. */
    function ozie_invoice_signed_view_url(string $invoiceNumber, int $ttlSeconds = 604800): ?string
    {
        $invoiceNumber = ozie_normalize_invoice_number($invoiceNumber);
        if ($invoiceNumber === '' || ozie_invoice_link_key() === '') {
            return null;
        }

        $host = (string) ($_SERVER['HTTP_HOST'] ?? '');
        if ($host === '' || !preg_match('/^[a-z0-9.-]+(?::[0-9]{1,5})?$/i', $host)) {
            return null;
        }

        $expires = time() + max(300, min($ttlSeconds, 604800));
        $signature = ozie_invoice_link_signature($invoiceNumber, $expires);
        if ($signature === '') {
            return null;
        }

        $forwardedProto = strtolower(trim((string) ($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '')));
        $isHttps = (!empty($_SERVER['HTTPS']) && strtolower((string) $_SERVER['HTTPS']) !== 'off')
            || $forwardedProto === 'https';
        $scheme = $isHttps ? 'https' : 'http';
        $scriptName = str_replace('\\', '/', (string) ($_SERVER['SCRIPT_NAME'] ?? '/index.php'));
        $directory = rtrim(dirname($scriptName), '/.');
        $indexPath = ($directory === '' ? '' : $directory) . '/index.php';

        $query = 'route=v1/retailer/invoice_view'
            . '&id=' . rawurlencode($invoiceNumber)
            . '&expires=' . $expires
            . '&token=' . rawurlencode($signature);

        return $scheme . '://' . $host . $indexPath . '?' . $query;
    }
}



if (!function_exists('ozie_invoice_website_view_url')) {
    /**
     * Build the same invoice URL used by the main Orderezee website.
     * The website's root invoice_view.php reads the business invoice number
     * from the `inv` query parameter and renders its native invoice layout.
     */
    function ozie_invoice_website_view_url(string $invoiceNumber): ?string
    {
        $invoiceNumber = ozie_normalize_invoice_number($invoiceNumber);
        if ($invoiceNumber === '') {
            return null;
        }

        $host = trim((string) ($_SERVER['HTTP_HOST'] ?? ''));
        if ($host === '' || !preg_match('/^[a-z0-9.-]+(?::[0-9]{1,5})?$/i', $host)) {
            return null;
        }

        $isHttps = (!empty($_SERVER['HTTPS']) && strtolower((string) $_SERVER['HTTPS']) !== 'off')
            || strtolower((string) ($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '')) === 'https'
            || !in_array(strtolower(preg_replace('/:\\d+$/', '', $host)), ['localhost', '127.0.0.1'], true);
        $scheme = $isHttps ? 'https' : 'http';

        return $scheme . '://' . $host . '/invoice_view.php?inv=' . rawurlencode($invoiceNumber);
    }
}

if (!function_exists('ozie_invoice_signed_link_is_valid')) {
    function ozie_invoice_signed_link_is_valid(string $invoiceNumber, int $expires, string $providedSignature): bool
    {
        $invoiceNumber = ozie_normalize_invoice_number($invoiceNumber);
        if ($invoiceNumber === '' || $expires < time() || $expires > time() + 604800 + 300 || $providedSignature === '') {
            return false;
        }

        $expected = ozie_invoice_link_signature($invoiceNumber, $expires);
        return $expected !== '' && hash_equals($expected, $providedSignature);
    }
}
