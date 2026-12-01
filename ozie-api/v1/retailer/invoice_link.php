<?php
if (!defined('OZIE_API')) {
    http_response_code(403);
    header('Content-Type: application/json; charset=utf-8');
    header('X-Content-Type-Options: nosniff');
    echo '{"success":false,"message":"Direct access is not permitted.","data":null,"errors":null}';
    exit;
}

$invoiceLinksFile = dirname(__DIR__, 2) . '/core/invoice_links.php';
if (!is_file($invoiceLinksFile)) {
    error_log('[ozie-api] Missing invoice-link helper: ' . $invoiceLinksFile);
    fail('Invoice link service is not installed. Please upload core/invoice_links.php.', 500);
}
require_once $invoiceLinksFile;

$user = require_auth();
$userId = (int) ($user['id'] ?? $user['user_id'] ?? 0);
$userType = strtolower(trim((string) ($user['user_type'] ?? $user['role'] ?? '')));
$invoiceRaw = $_GET['id'] ?? ($_GET['invoice_number'] ?? '');
$orderIdRaw = $_GET['order_id'] ?? '';

if ($userId <= 0 || !in_array($userType, ['retailer', 'salesman'], true)) {
    fail('Retailer or salesman access required.', 403);
}

if (!is_scalar($invoiceRaw) || !is_scalar($orderIdRaw)) {
    fail('Pass a valid invoice number or order_id.', 422);
}
$invoiceNumber = ozie_normalize_invoice_number((string) $invoiceRaw);
$orderId = ctype_digit(trim((string) $orderIdRaw)) ? (int) $orderIdRaw : 0;
if ($invoiceNumber === '' && $orderId <= 0) {
    fail('Pass invoice number/PO number in id=... or order_id=<retailer_order_id>.', 422);
}

try {
    $db = db();
    if (!$db instanceof mysqli) {
        throw new RuntimeException('Expected a MySQLi database connection.');
    }

    if ($invoiceNumber !== '') {
        $stmt = $db->prepare(
            "SELECT i.invoice_number, i.order_id
               FROM invoices i
               INNER JOIN retailer_orders r ON r.id = i.order_id
               LEFT JOIN purchase_orders p ON p.order_id = r.id
              WHERE (i.invoice_number = ? OR p.po_number = ? OR r.invoice_number = ?)
                AND ((? = 'retailer' AND r.user_id = ?) OR (? = 'salesman' AND r.salesman_id = ?))
              ORDER BY i.id DESC LIMIT 1"
        );
        if (!$stmt) {
            throw new RuntimeException('Unable to prepare invoice lookup.');
        }
        $stmt->bind_param('ssssisi', $invoiceNumber, $invoiceNumber, $invoiceNumber, $userType, $userId, $userType, $userId);
    } else {
        $stmt = $db->prepare(
            "SELECT i.invoice_number, i.order_id
               FROM invoices i
               INNER JOIN retailer_orders r ON r.id = i.order_id
              WHERE i.order_id = ?
                AND ((? = 'retailer' AND r.user_id = ?) OR (? = 'salesman' AND r.salesman_id = ?))
              LIMIT 1"
        );
        if (!$stmt) {
            throw new RuntimeException('Unable to prepare invoice lookup.');
        }
        $stmt->bind_param('isisi', $orderId, $userType, $userId, $userType, $userId);
    }
    $stmt->execute();
    $record = $stmt->get_result()->fetch_assoc();
    $stmt->close();

    if (!$record) {
        // Distinguish a PO awaiting manufacturer approval from a missing invoice.
        $lookupOrderId = $orderId;
        if ($lookupOrderId <= 0 && $invoiceNumber !== '') {
            $orderStmt = $db->prepare(
                "SELECT r.id, r.invoice_number, p.po_number, p.po_status
                   FROM retailer_orders r
                   LEFT JOIN purchase_orders p ON p.order_id = r.id
                  WHERE (r.invoice_number = ? OR p.po_number = ?)
                    AND ((? = 'retailer' AND r.user_id = ?) OR (? = 'salesman' AND r.salesman_id = ?))
                  ORDER BY p.id DESC LIMIT 1"
            );
            $orderStmt->bind_param('sssisi', $invoiceNumber, $invoiceNumber, $userType, $userId, $userType, $userId);
        } elseif ($lookupOrderId > 0) {
            $orderStmt = $db->prepare(
                "SELECT r.id, r.invoice_number, p.po_number, p.po_status
                   FROM retailer_orders r
                   LEFT JOIN purchase_orders p ON p.order_id = r.id
                  WHERE r.id = ?
                    AND ((? = 'retailer' AND r.user_id = ?) OR (? = 'salesman' AND r.salesman_id = ?))
                  ORDER BY p.id DESC LIMIT 1"
            );
            $orderStmt->bind_param('isisi', $lookupOrderId, $userType, $userId, $userType, $userId);
        } else {
            $orderStmt = null;
        }
        $orderState = null;
        if ($orderStmt) {
            $orderStmt->execute();
            $orderState = $orderStmt->get_result()->fetch_assoc();
            $orderStmt->close();
        }
        if ($orderState && strtolower((string) ($orderState['po_status'] ?? '')) !== 'completed') {
            fail('Invoice is not generated yet. It will be available after manufacturer approval.', 409, [
                'order_id' => (int) $orderState['id'],
                'po_number' => $orderState['po_number'] ?? $orderState['invoice_number'] ?? null,
                'po_status' => $orderState['po_status'] ?? 'pending',
            ]);
        }
        fail('Invoice not found for this retailer order. Please check the order approval status.', 404);
    }

    $url = ozie_invoice_signed_view_url((string) $record['invoice_number']);
    if (!$url) {
        fail('Unable to create a secure invoice URL. Please verify invoice link configuration.', 500);
    }

    ok([
        'order_id' => (int) $record['order_id'],
        'invoice_id' => (string) $record['invoice_number'],
        'invoice_number' => (string) $record['invoice_number'],
        'url' => $url,
        'invoice_view_url' => $url,
        'view_type' => 'signed_api_invoice_view',
        'expires_in_seconds' => 604800,
        'expires_at' => date('c', time() + 604800),
    ], 'Secure invoice link created successfully.');
} catch (Throwable $e) {
    error_log('[ozie-api] invoice-link lookup failed: ' . $e->getMessage());
    fail('Unable to create invoice link right now.', 500);
}
