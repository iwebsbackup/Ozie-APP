<?php
if (!defined('OZIE_API')) {
    http_response_code(403);
    header('Content-Type: text/html; charset=utf-8');
    header('X-Content-Type-Options: nosniff');
    echo '<!doctype html><html><body>Direct access is not permitted.</body></html>';
    exit;
}

// This endpoint intentionally returns the same HTML invoice page as the website.
ini_set('display_errors', '0');
ini_set('display_startup_errors', '0');
error_reporting(E_ALL);
header('Content-Type: text/html; charset=utf-8');
header('X-Content-Type-Options: nosniff');
header('X-Frame-Options: SAMEORIGIN');
header('Referrer-Policy: strict-origin-when-cross-origin');
header('Cache-Control: private, no-store, max-age=0');
header('Pragma: no-cache');
header('X-Robots-Tag: noindex, nofollow, noarchive');

function api_invoice_page_error(string $message, int $status): void
{
    http_response_code($status);
    $safe = htmlspecialchars($message, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
    echo '<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Invoice unavailable</title>';
    echo '<style>body{font-family:Arial,sans-serif;background:#f5f7fa;color:#202733;margin:0;padding:32px}.card{max-width:560px;margin:8vh auto;background:#fff;padding:28px;border:1px solid #e5e9ef;border-radius:12px}h1{font-size:22px;margin-top:0}p{line-height:1.6;color:#566273}</style></head><body><main class="card"><h1>Invoice unavailable</h1><p>' . $safe . '</p></main></body></html>';
    exit;
}

$invoiceLinksFile = dirname(__DIR__, 2) . '/core/invoice_links.php';
if (!is_file($invoiceLinksFile)) {
    error_log('[ozie-api] Missing invoice-link helper: ' . $invoiceLinksFile);
    api_invoice_page_error('Invoice viewing is temporarily unavailable. Please contact support.', 500);
}
require_once $invoiceLinksFile;

if (session_status() === PHP_SESSION_NONE) {
    @session_start();
}

$idRaw = $_GET['id'] ?? ($_GET['inv'] ?? ($_GET['invoice_number'] ?? ''));
$expiresRaw = $_GET['expires'] ?? '';
$signature = $_GET['token'] ?? '';
if (!is_scalar($idRaw)) {
    api_invoice_page_error('A valid invoice number is required.', 400);
}
$invoiceNumber = ozie_normalize_invoice_number((string) $idRaw);
if ($invoiceNumber === '') {
    api_invoice_page_error('A valid invoice number is required. Example: INV-N-1234-00149.', 400);
}

$hasExpires = is_scalar($expiresRaw) && trim((string) $expiresRaw) !== '';
$hasSignature = is_string($signature) && trim($signature) !== '';
$sessionUserId = (int) ($_SESSION['user_id'] ?? 0);
$sessionRole = strtolower(trim((string) ($_SESSION['user_type'] ?? '')));
$sessionOwnerColumn = '';

if ($hasExpires || $hasSignature) {
    if (!$hasExpires || !$hasSignature || !ctype_digit((string) $expiresRaw)) {
        api_invoice_page_error('This invoice link is invalid. Please generate a new link from your Orderezee account.', 403);
    }
    if (!ozie_invoice_signed_link_is_valid($invoiceNumber, (int) $expiresRaw, $signature)) {
        api_invoice_page_error('This invoice link has expired or is invalid. Please generate a new link from your Orderezee account.', 403);
    }
} else {
    // The ID-only URL is available only inside an authenticated retailer/salesman portal session.
    if ($sessionUserId <= 0 || !in_array($sessionRole, ['retailer', 'salesman'], true)) {
        api_invoice_page_error('Please sign in to your Orderezee retailer or salesman account to view this invoice.', 403);
    }
    $sessionOwnerColumn = ($sessionRole === 'retailer') ? 'r.user_id' : 'r.salesman_id';
}

try {
    $conn = db();
    if (!$conn instanceof mysqli) {
        throw new RuntimeException('Expected a MySQLi database connection.');
    }

    $invoiceSql = "SELECT
            i.invoice_number,
            i.invoice_date,
            i.payment_status AS inv_payment_status,
            i.payment_method AS inv_payment_method,
            i.subtotal,
            i.order_id,
            i.retailer_id,
            i.due_date,
            i.created_at,
            r.payment_status AS order_payment_status,
            r.payment_method AS order_payment_method,
            r.shipping_name,
            r.shipping_address,
            r.shipping_city,
            r.shipping_state,
            r.shipping_pincode,
            r.shipping_contact,
            r.bill_contactnumber,
            r.bill_address,
            r.bill_city,
            r.bill_state,
            r.bill_pincode,
            r.bill_gst
        FROM invoices i
        INNER JOIN retailer_orders r ON r.id = i.order_id
        WHERE i.invoice_number = ?";
    if ($sessionOwnerColumn !== '') {
        $invoiceSql .= " AND {$sessionOwnerColumn} = ?";
    }
    $invoiceSql .= ' LIMIT 1';

    $invoiceStmt = $conn->prepare($invoiceSql);
    if ($sessionOwnerColumn !== '') {
        $invoiceStmt->bind_param('si', $invoiceNumber, $sessionUserId);
    } else {
        $invoiceStmt->bind_param('s', $invoiceNumber);
    }
    $invoiceStmt->execute();
    $order = $invoiceStmt->get_result()->fetch_assoc();
    $invoiceStmt->close();

    if (!$order) {
        api_invoice_page_error('Invoice not found or you do not have permission to view it.', 404);
    }

    $order_id = (int) $order['order_id'];
    $current_retailer_id = (int) $order['retailer_id'];

    $itemsStmt = $conn->prepare('SELECT * FROM retailer_order_details WHERE order_id = ? ORDER BY id ASC');
    $itemsStmt->bind_param('i', $order_id);
    $itemsStmt->execute();
    $items_list = $itemsStmt->get_result()->fetch_all(MYSQLI_ASSOC);
    $itemsStmt->close();

    $product_names = [];
    $productResult = $conn->query('SELECT id, name FROM products');
    while ($product = $productResult->fetch_assoc()) {
        $product_names[(int) $product['id']] = (string) $product['name'];
    }
    $productResult->free();

    // Match website invoice calculation: active retailer schemes, special discounts,
    // return replacement credit and credit-term due-date calculation.
    if (!function_exists('getApplicableSchemes')) {
        function getApplicableSchemes(mysqli $conn, $product_id, $retailer_id, $qty): array
        {
            $today = date('Y-m-d');
            $stmt = $conn->prepare("SELECT * FROM schemes
                WHERE (product_id = ? OR product_id = 0 OR product_id IS NULL)
                  AND status = 'active'
                  AND ? BETWEEN start_date AND end_date
                  AND (retailer_id = '0' OR FIND_IN_SET(?, retailer_id))
                  AND min_qty <= ?");
            $productId = (int) $product_id;
            $retailerId = (string) $retailer_id;
            $quantity = (int) $qty;
            $stmt->bind_param('issi', $productId, $today, $retailerId, $quantity);
            $stmt->execute();
            $res = $stmt->get_result();
            $bestDiscount = null;
            $bestFree = null;
            $maxCredit = 0;
            $appliedSchemes = [];
            while ($s = $res->fetch_assoc()) {
                $schemeData = [
                    'type' => (string) ($s['scheme_type'] ?? ''),
                    'title' => (string) ($s['scheme_title'] ?? ''),
                    'details' => '',
                ];
                if (($s['scheme_type'] ?? '') === 'DISCOUNT') {
                    if (!$bestDiscount || (float) $s['discount'] > (float) $bestDiscount['discount']) $bestDiscount = $s;
                    $schemeData['details'] = (string) $s['discount'] . '% Discount';
                    $appliedSchemes[] = $schemeData;
                } elseif (($s['scheme_type'] ?? '') === 'FREE') {
                    if (!$bestFree || (int) $s['free_qty'] > (int) $bestFree['free_qty']) $bestFree = $s;
                    $schemeData['details'] = 'Buy ' . (int) $s['buy_qty'] . ' Get ' . (int) $s['free_qty'] . ' Free';
                    $appliedSchemes[] = $schemeData;
                } elseif (($s['scheme_type'] ?? '') === 'CREDIT') {
                    $maxCredit = max($maxCredit, (int) ($s['credit_days'] ?? 0));
                    $schemeData['details'] = (int) ($s['credit_days'] ?? 0) . ' Days Credit';
                    $appliedSchemes[] = $schemeData;
                } elseif (in_array(($s['scheme_type'] ?? ''), ['CASHBACK', 'BONUS'], true)) {
                    $schemeData['details'] = (string) $s['scheme_type'] . ' Offer';
                    $appliedSchemes[] = $schemeData;
                }
            }
            $stmt->close();
            return ['discount' => $bestDiscount, 'free' => $bestFree, 'credit' => $maxCredit, 'all_schemes' => $appliedSchemes];
        }
    }

    $special_discounts = [];
    $discountStmt = $conn->prepare("SELECT * FROM retailer_temp_discounts
        WHERE retailer_id = ? AND order_id = ? AND status = 'used'");
    $discountStmt->bind_param('ii', $current_retailer_id, $order_id);
    $discountStmt->execute();
    $discountResult = $discountStmt->get_result();
    while ($temp_discount = $discountResult->fetch_assoc()) {
        $product_id = (int) $temp_discount['product_id'];
        $product_name = $product_names[$product_id] ?? ('Product ID: ' . $product_id);
        $original_price = (float) $temp_discount['original_price'];
        $temp_price = (float) $temp_discount['temp_price'];
        $discount_percentage = $original_price > 0 ? round((($original_price - $temp_price) / $original_price) * 100, 1) : 0;
        $special_discounts[$product_id] = [
            'product_id' => $product_id,
            'product_name' => $product_name,
            'clean_name' => $product_name,
            'original_price' => $original_price,
            'temp_price' => $temp_price,
            'discount_percentage' => $discount_percentage,
            'discount_amount' => $original_price - $temp_price,
            'reason' => $temp_discount['reason'] ?? 'Special Discount',
            'quantity' => 1,
        ];
    }
    $discountStmt->close();

    foreach ($special_discounts as &$discount) {
        foreach ($items_list as $item) {
            if ((int) $item['product_id'] === (int) $discount['product_id']) {
                $discount['quantity'] = max(1, (int) $item['product_quantity']);
                break;
            }
        }
    }
    unset($discount);

    $max_credit_days = 0;
    foreach ($items_list as $item) {
        $schemes = getApplicableSchemes($conn, $item['product_id'], $current_retailer_id, (int) $item['product_quantity']);
        $max_credit_days = max($max_credit_days, (int) ($schemes['credit'] ?? 0));
    }

    $retailerStmt = $conn->prepare('SELECT credit_duration FROM retailer WHERE user_id = ? LIMIT 1');
    $retailerStmt->bind_param('i', $current_retailer_id);
    $retailerStmt->execute();
    $retailerInfo = $retailerStmt->get_result()->fetch_assoc() ?: [];
    $retailerStmt->close();
    $default_credit_duration = (int) ($retailerInfo['credit_duration'] ?? 0);
    $credit_days_final = $max_credit_days > 0 ? $max_credit_days : $default_credit_duration;

    if (empty($order['due_date']) || $order['due_date'] === '0000-00-00') {
        $baseDate = !empty($order['invoice_date']) ? strtotime((string) $order['invoice_date']) : false;
        if ($baseDate !== false) {
            $calculated_due_date = date('Y-m-d', $baseDate + (($credit_days_final > 0 ? $credit_days_final : 0) * 86400));
            $dueUpdate = $conn->prepare('UPDATE invoices SET due_date = ? WHERE invoice_number = ?');
            $dueUpdate->bind_param('ss', $calculated_due_date, $invoiceNumber);
            $dueUpdate->execute();
            $dueUpdate->close();
            $order['due_date'] = $calculated_due_date;
        }
    }
} catch (Throwable $e) {
    error_log('[ozie-api] invoice view failed: ' . $e->getMessage());
    api_invoice_page_error('The invoice could not be loaded right now. Please try again later.', 500);
}

$esc = static function ($value): string {
    return htmlspecialchars((string) ($value ?? ''), ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
};

$user_type = $sessionRole !== '' ? $sessionRole : 'retailer';
switch (strtolower($user_type)) {
    case 'salesman':
        $dashboardLink = '/salesman-dashboard.php';
        break;
    case 'retailer':
        $dashboardLink = '/retailer-dashboard.php';
        break;
    default:
        $dashboardLink = '/';
}

if (!function_exists('getAmountInWordsView')) {
    function getAmountInWordsView($number): string
    {
        $number = (float) $number;
        $decimal = (int) round(($number - floor($number)) * 100);
        $no = (int) floor($number);
        $words = [
            0 => '', 1 => 'One', 2 => 'Two', 3 => 'Three', 4 => 'Four', 5 => 'Five',
            6 => 'Six', 7 => 'Seven', 8 => 'Eight', 9 => 'Nine', 10 => 'Ten',
            11 => 'Eleven', 12 => 'Twelve', 13 => 'Thirteen', 14 => 'Fourteen',
            15 => 'Fifteen', 16 => 'Sixteen', 17 => 'Seventeen', 18 => 'Eighteen',
            19 => 'Nineteen', 20 => 'Twenty', 30 => 'Thirty', 40 => 'Forty',
            50 => 'Fifty', 60 => 'Sixty', 70 => 'Seventy', 80 => 'Eighty', 90 => 'Ninety',
        ];
        $digits = ['', 'Hundred', 'Thousand', 'Lakh', 'Crore'];
        $parts = [];
        $i = 0;
        while ($no > 0 && $i < count($digits)) {
            $divider = ($i === 1) ? 10 : 100;
            $numberPart = $no % $divider;
            $no = (int) floor($no / $divider);
            if ($numberPart > 0) {
                if ($numberPart < 21) $word = $words[$numberPart];
                else $word = $words[(int) (floor($numberPart / 10) * 10)] . ' ' . $words[$numberPart % 10];
                $parts[] = trim($word . ' ' . $digits[$i]);
            }
            $i += ($divider === 10) ? 1 : 1;
        }
        $rupees = $parts ? implode(' ', array_reverse($parts)) . ' Rupees' : 'Zero Rupees';
        $paise = $decimal > 0 ? ' and ' . $words[(int) floor($decimal / 10) * 10] . ' ' . $words[$decimal % 10] . ' Paise' : '';
        return trim($rupees . $paise . ' Only');
    }
}

// The web invoice uses these fields; normalize null values to safe strings.
foreach (['invoice_number', 'invoice_date', 'due_date', 'created_at', 'inv_payment_status', 'inv_payment_method',
          'bill_contactnumber', 'bill_address', 'bill_city', 'bill_state', 'bill_pincode', 'bill_gst',
          'shipping_name', 'shipping_address', 'shipping_city', 'shipping_state', 'shipping_pincode', 'shipping_contact'] as $field) {
    if (!isset($order[$field])) $order[$field] = '';
}
$status = strtolower((string) $order['inv_payment_status']);

?>
<!DOCTYPE html>
<html lang="en">

<head>
    <meta charset="UTF-8">
    <meta name="viewport"
        content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover, shrink-to-fit=no">
    <meta name="apple-mobile-web-app-capable" content="yes">
    <meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
    <meta name="mobile-web-app-capable" content="yes">
    <meta name="theme-color" content="#1a5fce">
    <title>Invoice_<?= $esc($order['invoice_number']) ?></title>
    <link
        href="https://fonts.googleapis.com/css2?family=Montserrat:wght@400;500;600;700&family=Source+Sans+Pro:wght@300;400;600&display=swap"
        rel="stylesheet">
    <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
    <link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.css" rel="stylesheet">
    <style>
        :root {
            --invoice-blue: #1a5fce;
            --invoice-blue-light: #e8f1ff;
            --invoice-blue-dark: #0d4a9e;
            --invoice-gray: #4a5568;
            --invoice-border: #e2e8f0;
            --special-discount: #8b5cf6;
            --special-discount-light: #f3f0ff;
            --special-discount-dark: #7c3aed;
            --safe-area-top: env(safe-area-inset-top, 0px);
            --safe-area-bottom: env(safe-area-inset-bottom, 0px);
            --app-max-width: 480px;
        }

        body {
            background-color: #f8fafc;
            font-family: 'Source Sans Pro', -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
            color: #000000;
            line-height: 1.6;
            margin: 0;
            padding: 0;
            overflow-x: hidden;
            display: flex;
            flex-direction: column;
            align-items: center;
        }

        .app-shell {
            width: 100%;
            max-width: var(--app-max-width);
            margin: 0 auto;
            background-color: #f8fafc;
            position: relative;
            min-height: 100vh;
            box-shadow: 0 0 20px rgba(0, 0, 0, 0.02);
        }

        .company-name,
        .invoice-title,
        .invoice-number,
        .info-label,
        .invoice-table thead th,
        .summary-total,
        .status-stamp {
            font-family: 'Montserrat', sans-serif;
            letter-spacing: 0.4px;
        }

        .info-label,
        .invoice-table thead th,
        .summary-total span:first-child,
        .company-name,
        .invoice-title {
            color: var(--invoice-blue);
        }

        .invoice-wrapper {
            max-width: 900px;
            margin: 30px auto;
            padding: 0 15px;
        }

        .invoice-card {
            background: #ffffff;
            border: 1px solid var(--invoice-border);
            border-radius: 12px;
            box-shadow: 0 5px 20px rgba(26, 95, 206, 0.08);
            position: relative;
            overflow: hidden;
        }

        .invoice-header {
            padding: 40px 50px;
            background: linear-gradient(135deg, var(--invoice-blue-light) 0%, #ffffff 100%);
            border-bottom: 2px solid var(--invoice-blue);
        }

        .company-name {
            font-weight: 700;
            font-size: 28px;
            margin-bottom: 5px;
        }

        .company-sub {
            font-size: 13px;
            color: #333;
            font-weight: 600;
            line-height: 1.4;
        }

        .invoice-title {
            font-size: 42px;
            text-transform: uppercase;
            letter-spacing: 3px;
            opacity: 0.8;
            margin-bottom: 5px;
        }

        .invoice-number {
            font-size: 24px;
            font-weight: 600;
            color: var(--invoice-blue-dark);
        }

        .info-label {
            font-size: 11px;
            text-transform: uppercase;
            letter-spacing: 1px;
            margin-bottom: 8px;
            display: block;
        }

        .info-value {
            font-size: 15px;
            color: #2d3748;
            font-weight: 500;
        }

        .info-highlight {
            color: var(--invoice-blue-dark);
            font-weight: 600;
        }

        .invoice-table thead th {
            background-color: var(--invoice-blue-light);
            padding: 16px 20px;
            font-size: 12px;
            text-transform: uppercase;
            color: var(--invoice-blue-dark);
            border-bottom: 2px solid var(--invoice-blue);
        }

        .invoice-table tbody td {
            padding: 18px 20px;
            font-size: 15px;
            border-bottom: 1px solid #edf2f7;
            vertical-align: middle;
            font-weight: 500;
        }

        .status-stamp {
            position: absolute;
            top: 40px;
            right: 30px;
            transform: rotate(-12deg);
            opacity: 0.1;
            font-size: 65px;
            font-weight: 900;
            color: var(--invoice-blue);
            padding: 15px 40px;
            border: 8px solid var(--invoice-blue);
            border-radius: 8px;
            pointer-events: none;
            user-select: none;
            z-index: 1;
        }

        .summary-box {
            background: linear-gradient(135deg, var(--invoice-blue-light) 0%, #f0f7ff 100%);
            padding: 30px 40px;
            border-top: 2px solid var(--invoice-blue);
            border-radius: 0;
        }

        .summary-row {
            display: flex;
            justify-content: space-between;
            padding: 10px 0;
            font-size: 15px;
        }

        .summary-total {
            font-size: 20px;
            font-weight: 700;
            color: var(--invoice-blue-dark);
            padding: 15px 0;
            border-top: 2px solid var(--invoice-blue);
        }

        .invoice-footer {
            font-size: 13px;
            color: var(--invoice-gray);
            text-align: center;
            padding: 20px;
            background: #f8fafc;
            border-top: 1px solid var(--invoice-border);
            border-radius: 0 0 12px 12px;
        }

        .btn-outline-blue {
            color: var(--invoice-blue);
            border-color: var(--invoice-blue);
            background: transparent;
            transition: all 0.2s;
            height: 50px;
            border-radius: 12px;
            font-weight: 600;
            -webkit-touch-callout: none;
        }

        .btn-outline-blue:active {
            background-color: var(--invoice-blue);
            color: white;
            transform: scale(0.96);
        }

        .btn-danger {
            background: #dc3545;
            color: white;
            border: none;
            transition: all 0.2s;
            height: 50px;
            border-radius: 12px;
            font-weight: 600;
            -webkit-touch-callout: none;
        }

        .btn-danger:active {
            transform: scale(0.96);
            opacity: 0.9;
        }

        .scheme-badge {
            display: inline-block;
            margin: 2px;
            padding: 2px 6px;
            border-radius: 3px;
            font-size: 10px;
            font-weight: 600;
            text-transform: uppercase;
        }

        .scheme-discount {
            background: #3b82f6;
            color: white;
        }

        .scheme-free {
            background: #10b981;
            color: white;
        }

        .scheme-credit {
            background: #f59e0b;
            color: white;
        }

        .scheme-cashback {
            background: #ec4899;
            color: white;
        }

        .scheme-bonus {
            background: #8b5cf6;
            color: white;
        }

        .scheme-other {
            background: #6b7280;
            color: white;
        }

        .special-discount-indicator {
            display: flex;
            align-items: center;
            gap: 8px;
            margin-bottom: 5px;
            padding: 4px 8px;
            background: var(--special-discount-light);
            border-radius: 20px;
            border-left: 3px solid var(--special-discount);
        }

        .special-discount-icon {
            color: var(--special-discount);
            font-size: 14px;
            flex-shrink: 0;
        }

        .special-discount-text {
            color: var(--special-discount-dark);
            font-weight: 600;
            font-size: 12px;
        }

        .special-discount-badge {
            background: var(--special-discount);
            color: white;
            padding: 2px 8px;
            border-radius: 12px;
            font-size: 10px;
            font-weight: 600;
            display: inline-block;
        }

        .price-comparison {
            display: flex;
            flex-direction: column;
            align-items: center;
            gap: 2px;
        }

        .original-price {
            text-decoration: line-through;
            color: #6b7280;
            font-size: 11px;
        }

        .special-price {
            color: var(--special-discount);
            font-weight: 700;
            font-size: 14px;
        }

        .savings-badge {
            background: var(--special-discount);
            color: white;
            padding: 2px 6px;
            border-radius: 10px;
            font-size: 9px;
            font-weight: 600;
            white-space: nowrap;
        }

        .text-purple {
            color: var(--special-discount) !important;
        }

        .bg-purple-light {
            background-color: rgba(139, 92, 246, 0.1) !important;
        }

        .text-green {
            color: #28a745 !important;
        }

        .bank-details-card {
            border: 1px dashed var(--invoice-blue);
            border-radius: 8px;
            background: #ffffff;
            padding: 15px;
            margin-top: 15px;
        }

        .bank-details-card h6 {
            color: var(--invoice-blue-dark);
            font-weight: bold;
            text-transform: uppercase;
            font-size: 12px;
            margin-bottom: 8px;
        }

        .bank-details-card p {
            font-size: 12px;
            margin-bottom: 4px;
            color: #333;
        }

        .amount-words-box {
            background: #ffffff;
            border: 1px solid var(--invoice-border);
            padding: 12px 15px;
            margin-top: 15px;
            border-radius: 8px;
            font-size: 13px;
            font-weight: bold;
            color: #2d3748;
        }

        .signature-section-web {
            margin-top: 30px;
            border-top: 1px solid var(--invoice-border);
            padding-top: 20px;
        }

        .signature-block {
            text-align: center;
            font-size: 13px;
            margin-bottom: 20px;
        }

        .signature-line-web {
            width: 150px;
            border-bottom: 1px solid #4a5568;
            margin: 40px auto 10px auto;
        }

        @media (max-width: 576px) {
            .invoice-header {
                padding: 30px 20px;
            }

            .company-name {
                font-size: 22px;
            }

            .invoice-title {
                font-size: 32px;
            }

            .invoice-number {
                font-size: 18px;
            }

            .invoice-table thead th {
                padding: 12px 10px;
                font-size: 10px;
            }

            .invoice-table tbody td {
                padding: 14px 10px;
                font-size: 13px;
            }

            .summary-box {
                padding: 20px 15px;
            }

            .status-stamp {
                font-size: 40px;
                top: 20px;
                right: 15px;
                padding: 10px 20px;
                border-width: 4px;
            }

            .price-comparison {
                flex-direction: column;
                gap: 2px;
            }

            .original-price {
                font-size: 9px;
            }

            .special-price {
                font-size: 12px;
            }

            .savings-badge {
                font-size: 8px;
                padding: 1px 4px;
            }

            .special-discount-indicator {
                padding: 2px 6px;
                gap: 4px;
            }

            .special-discount-text {
                font-size: 10px;
            }
        }

        .btn-outline-blue:active,
        .btn-danger:active,
        .nav-link-btn:active {
            transform: scale(0.96);
        }

        img {
            max-width: 100%;
            height: auto;
        }

        html,
        body {
            max-width: 100%;
            overflow-x: hidden;
        }

        .bottom-actions {
            position: sticky;
            bottom: 0;
            left: 0;
            right: 0;
            background: rgba(255, 255, 255, 0.9);
            backdrop-filter: blur(15px);
            -webkit-backdrop-filter: blur(15px);
            padding: 12px 16px calc(12px + var(--safe-area-bottom));
            border-top: 1px solid rgba(0, 0, 0, 0.05);
            display: flex;
            gap: 12px;
            z-index: 1000;
            width: 100%;
            max-width: var(--app-max-width);
            margin: 0 auto;
        }

        /* Print Specific Styling */
        @media print {
            .no-print, .no-print * {
                display: none !important;
            }
            body {
                background: #ffffff !important;
                background-color: #ffffff !important;
                padding: 0 !important;
                margin: 0 !important;
            }
            .app-shell {
                max-width: 100% !important;
                box-shadow: none !important;
                min-height: auto !important;
                background: #ffffff !important;
            }
            .invoice-wrapper {
                max-width: 100% !important;
                padding: 0 !important;
                margin: 0 !important;
            }
            .invoice-card {
                box-shadow: none !important;
                border: none !important;
                background: #ffffff !important;
            }
        }
    </style>
</head>

<body>
    <div class="app-shell">
        <div class="invoice-wrapper">
            <div class="d-flex align-items-center justify-content-between mb-4 no-print gap-2">
                <a href="<?= $esc($dashboardLink) ?>"
                    class="btn btn-outline-blue flex-fill text-center d-flex align-items-center justify-content-center">
                    <i class="bi bi-arrow-left me-2"></i> Back
                </a>
                <button onclick="window.print();"
                    class="btn btn-outline-blue flex-fill text-center d-flex align-items-center justify-content-center">
                    <i class="bi bi-printer-fill me-2"></i> Print
                </button>
                <a href="/generate-invoice-pdf.php?inv=<?= rawurlencode((string) $order['invoice_number']) ?>"
                    class="btn btn-danger flex-fill text-center d-flex align-items-center justify-content-center"
                    target="_blank">
                    <i class="bi bi-file-earmark-pdf-fill me-2"></i> PDF
                </a>
            </div>

            <div class="invoice-card">
                <?php
                $status = strtolower($order['inv_payment_status']);
                if ($status === 'paid') {
                    $stampText = 'PAID';
                    $stampColor = '#198754';
                } elseif ($status === 'due' || $status === 'pending') {
                    $stampText = 'PENDING';
                    $stampColor = '#ffc107';
                } else {
                    $stampText = 'UNPAID';
                    $stampColor = '#dc3545';
                }
                ?>
                <div class="status-stamp" style="color: <?= $stampColor ?>; border-color: <?= $stampColor ?>;">
                    <?= $stampText ?>
                </div>

                <div class="invoice-header">
                    <div class="row align-items-center">
                        <div class="col-lg-6">
                            <div class="company-name">Karma Bhutia</div>
                            <div class="company-sub">
                                M/s Karma Bhutia<br>
                                Sole - Distributor <br> Mayell & Freser Pvt Ltd.<br>
                                Sikkim
                            </div>
                        </div>
                        <div class="col-lg-6 text-lg-end mt-4 mt-lg-0">
                            <div class="invoice-title">Invoice</div>
                            <div class="invoice-number">#<?= $esc($order['invoice_number']) ?></div>
                        </div>
                    </div>
                </div>

                <div class="px-5 py-4" style="padding: 20px !important;">
                    <div class="row g-4">
                        <div class="col-md-4 col-lg-4">
                            <span class="info-label">Billing Details</span>
                            <div class="info-value">
                                <div class="info-highlight mb-2"><?= $esc($order['bill_contactnumber']) ?></div>
                                <div class="mb-1"><?= $esc($order['bill_address']) ?>,</div>
                                <div class="mb-1"><?= $esc($order['bill_city']) ?>,
                                    <?= $esc($order['bill_state']) ?>
                                </div>
                                <div class="mb-2">PIN: <?= $esc($order['bill_pincode']) ?></div>
                                <?php if ($order['bill_gst']): ?>
                                    <div class="small blue-accent">GSTIN: <?= $esc($order['bill_gst']) ?></div>
                                <?php endif; ?>
                            </div>
                        </div>

                        <div class="col-md-4 col-lg-4">
                            <span class="info-label">Shipping Details</span>
                            <div class="info-value">
                                <div class="info-highlight mb-2"><?= $esc($order['shipping_name']) ?></div>
                                <div class="mb-1"><?= $esc($order['shipping_address']) ?>,</div>
                                <div class="mb-1"><?= $esc($order['shipping_city']) ?>,
                                    <?= $esc($order['shipping_state']) ?>
                                </div>
                                <div class="mb-2">PIN: <?= $esc($order['shipping_pincode']) ?></div>
                                <div class="small blue-accent">Phone: <?= $esc($order['shipping_contact']) ?></div>
                            </div>
                        </div>

                        <div class="col-md-4 col-lg-4 text-lg-end">
                            <div class="mb-3">
                                <span class="info-label">Invoice Date</span>
                                <div class="info-value info-highlight">
                                    <?php echo date("d M Y", strtotime($order['invoice_date'])); ?>
                                </div>
                            </div>
                            <?php
                            if (strtolower($status) !== 'paid'):
                                if ($order['due_date'] && $order['due_date'] != '0000-00-00'):
                                    ?>
                                    <div class="mb-3">
                                        <span class="info-label">Due Date</span>
                                        <div class="info-value info-highlight text-danger">
                                            <?= date('d M Y', strtotime($order['due_date'])) ?>
                                            <?= ($credit_days_final > 0) ? "($credit_days_final Days)" : "" ?>
                                        </div>
                                    </div>
                                    <?php
                                endif;
                            endif;
                            ?>

                            <div class="mb-3">
                                <span class="info-label">Payment Method</span>
                                <div class="info-value info-highlight text-uppercase">
                                    <?= $esc($order['inv_payment_method']) ?>
                                
                                </div>
                            </div>
                            
                            <div>
                                <span class="info-label">Payment Status</span>
                                <div class="info-value">
                                    <span class="badge"
                                        style="background-color: <?= ($order['inv_payment_status'] === 'paid') ? '#198754' : '#ffc107' ?>; color: white; padding: 6px 14px; border-radius: 20px; font-size: 13px;">
                                        <?= $esc(ucfirst((string) $order['inv_payment_status'])) ?>
                                    </span>
                                </div>
                            </div>
                        </div>
                    </div>
                </div>

                <div class="px-4 pb-4">
                    <div style="overflow-x: auto;">
                        <table class="invoice-table" style="width: 100%;">
                            <thead>
                                <tr>
                                    <th style="width: 45%; text-align: left;">Product Description</th>
                                    <th style="width: 20%; text-align: center;">Unit Price</th>
                                    <th style="width: 15%; text-align: center;">Quantity</th>
                                    <th style="width: 20%; text-align: right;">Total Amount</th>
                                </tr>
                            </thead>
                            <tbody>
                                <?php
                                $gross_total = 0;
                                $sum_perc_discount = 0;
                                $sum_free_value = 0;
                                $sum_return_credit = 0;
                                $special_discount_savings = 0;
                                $net_total = 0;

                                foreach ($items_list as $item) {
                                    $p_name_full = $item['product_name'] ?: 'Item Details Pending';

                                    if (strpos($p_name_full, "\n") !== false) {
                                        $p_name_lines = explode("\n", $p_name_full);
                                        $clean_product_name = trim($p_name_lines[0]);
                                    } else {
                                        $clean_product_name = $p_name_full;
                                    }

                                    if (empty($clean_product_name) || $clean_product_name == 'Item Details Pending') {
                                        $clean_product_name = isset($product_names[$item['product_id']]) ?
                                            $product_names[$item['product_id']] : "Product ID: " . $item['product_id'];
                                    }

                                    $p_price = (float) $item['product_price'];
                                    $p_qty = (int) $item['product_quantity'];
                                    $original_price = $p_price;
                                    $has_special_discount = false;
                                    $special_discount_info = null;

                                    // Check for special discount from retailer_temp_discounts only
                                    if (isset($special_discounts[$item['product_id']])) {
                                        $has_special_discount = true;
                                        $special_discount_info = $special_discounts[$item['product_id']];
                                        $original_price = $special_discount_info['original_price'];
                                        $p_price = $special_discount_info['temp_price'];
                                        $special_discount_savings += ($special_discount_info['original_price'] - $special_discount_info['temp_price']) * $p_qty;
                                    }

                                    $is_return_item = strpos($clean_product_name, 'Return Replacement') !== false ||
                                        strpos($p_name_full, 'Return Replacement') !== false;
                                    $row_gross = $original_price * $p_qty;
                                    $row_net = $p_price * $p_qty;
                                    $scheme_text = "";
                                    $scheme_badges = [];

                                    if ($is_return_item) {
                                        $product_id = $item['product_id'];
                                        $price_query = mysqli_query($conn, "SELECT price FROM products WHERE id = $product_id");
                                        $original_price = ($price_query && mysqli_num_rows($price_query) > 0) ? (float) mysqli_fetch_assoc($price_query)['price'] : 0;
                                        $row_gross = $original_price * $p_qty;
                                        $row_net = 0;
                                        $sum_return_credit += $row_gross;
                                        $scheme_text = "• <b>Return Replacement Item</b> (No Charge)";
                                    } else {
                                        // Only apply schemes if no special discount
                                        if (!$has_special_discount) {
                                            $schemes = getApplicableSchemes($conn, $item['product_id'], $current_retailer_id, $p_qty);

                                            if (!empty($schemes['all_schemes'])) {
                                                foreach ($schemes['all_schemes'] as $scheme) {
                                                    $badge_class = '';
                                                    switch ($scheme['type']) {
                                                        case 'DISCOUNT':
                                                            $badge_class = 'scheme-discount';
                                                            break;
                                                        case 'FREE':
                                                            $badge_class = 'scheme-free';
                                                            break;
                                                        case 'CREDIT':
                                                            $badge_class = 'scheme-credit';
                                                            break;
                                                        case 'CASHBACK':
                                                            $badge_class = 'scheme-cashback';
                                                            break;
                                                        case 'BONUS':
                                                            $badge_class = 'scheme-bonus';
                                                            break;
                                                        default:
                                                            $badge_class = 'scheme-other';
                                                    }
                                                    $scheme_badges[] = '<span class="scheme-badge ' . $badge_class . '">' . htmlspecialchars((string) $scheme['type'], ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8') . '</span>';
                                                }
                                            }

                                            if (!empty($schemes['discount'])) {
                                                $disc_perc = (float) $schemes['discount']['discount'];
                                                $disc_amt = $row_net * ($disc_perc / 100);
                                                $row_net -= $disc_amt;
                                                $sum_perc_discount += $disc_amt;
                                                $scheme_text .= "• {$disc_perc}% Discount (-₹" . number_format($disc_amt, 2) . ")<br>";
                                            }

                                            if (!empty($schemes['free'])) {
                                                $buy = (int) $schemes['free']['buy_qty'];
                                                $free = (int) $schemes['free']['free_qty'];
                                                if ($buy > 0) {
                                                    $free_qty = floor($p_qty / $buy) * $free;
                                                    if ($free_qty > 0) {
                                                        $free_val = $free_qty * $p_price;
                                                        $row_net -= $free_val;
                                                        $sum_free_value += $free_val;
                                                        $scheme_text .= "• {$free_qty} FREE Items (₹" . number_format($free_val, 2) . ")<br>";
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    $gross_total += $row_gross;
                                    $net_total += $row_net;
                                    ?>
                                    <tr>
                                        <td>
                                            <div class="fw-bold"><?= htmlspecialchars($clean_product_name) ?></div>
                                            <div class="small text-muted">SKU:
                                                <?= str_pad($item['product_id'] ?? 0, 4, '0', STR_PAD_LEFT) ?>
                                            </div>

                                            <?php if ($has_special_discount && $special_discount_info): ?>
                                                <div class="special-discount-indicator mt-1">
                                                    <i class="bi bi-tags-fill special-discount-icon"></i>
                                                    <span class="special-discount-text">
                                                        Special: (Save
                                                        ₹<?= number_format(($special_discount_info['original_price'] - $special_discount_info['temp_price']), 2) ?>)
                                                    </span>
                                                    <?php if (!empty($special_discount_info['reason']) && $special_discount_info['reason'] != 'Special Discount'): ?>
                                                        <span
                                                            class="special-discount-badge"><?= htmlspecialchars($special_discount_info['reason']) ?></span>
                                                    <?php endif; ?>
                                                </div>
                                            <?php endif; ?>

                                            <?php if (!empty($scheme_badges)): ?>
                                                <div class="mt-1"><?php echo implode(' ', $scheme_badges); ?></div>
                                            <?php endif; ?>

                                            <?php if ($scheme_text && !$has_special_discount): ?>
                                                <div class="small <?= $is_return_item ? 'text-warning' : 'text-success' ?> mt-1"
                                                    style="font-size: 11px; line-height: 1.3;"><?= $scheme_text ?></div>
                                            <?php endif; ?>
                                        </td>
                                        <td class="text-center">
                                            <?php if ($has_special_discount && $special_discount_info): ?>
                                                <div class="price-comparison">
                                                    <span
                                                        class="original-price">₹<?= number_format($special_discount_info['original_price'], 2) ?></span>
                                                    <span
                                                        class="special-price">₹<?= number_format($special_discount_info['temp_price'], 2) ?></span>
                                                    <span class="savings-badge">
                                                        <?= $special_discount_info['discount_percentage'] ?>%
                                                    </span>
                                                </div>
                                            <?php else: ?>
                                                ₹<?= number_format($is_return_item ? 0 : $p_price, 2) ?>
                                            <?php endif; ?>
                                        </td>
                                        <td class="text-center"><?= $p_qty ?></td>
                                        <td class="text-end fw-bold">₹<?= number_format($row_net, 2) ?></td>
                                    </tr>
                                <?php } ?>
                            </tbody>
                        </table>
                    </div>
                </div>

                <div class="summary-box">
                    <div class="row">
                        <div class="col-lg-7 mb-4 mb-lg-0">
                            <!-- Bank details block -->
                            <div class="bank-details-card mb-3">
                                <h6>Our Bank Details</h6>
                                <p><strong>Bank Name:</strong> Karnataka Bank Ltd.</p>
                                <p><strong>Account Number:</strong> 282200010001101</p>
                                <p><strong>IFSC Code:</strong> KARB0000282</p>
                            </div>

                            <div class="footer-note" style="font-size: 11px; color: #4a5568;">
                                <strong>Note:</strong> Goods once sold shall not be taken back our responsibility cease on the goods leaving our godown.
                            </div>
                        </div>
                        <div class="col-lg-5">
                            <div class="summary-row">
                                <span>Subtotal (All Items)</span>
                                <span class="fw-bold">₹<?= number_format($gross_total, 2) ?></span>
                            </div>

                            <?php if ($special_discount_savings > 0): ?>
                                <div class="summary-row text-purple fw-bold">
                                    <span>Special Discount</span>
                                    <span>- ₹<?= number_format($special_discount_savings, 2) ?></span>
                                </div>
                            <?php endif; ?>

                            <?php if ($sum_perc_discount > 0): ?>
                                <div class="summary-row text-green">
                                    <span>Scheme Discount</span>
                                    <span>- ₹<?= number_format($sum_perc_discount, 2) ?></span>
                                </div>
                            <?php endif; ?>

                            <?php if ($sum_free_value > 0): ?>
                                <div class="summary-row text-green">
                                    <span>Buy X get Y</span>
                                    <span>- ₹<?= number_format($sum_free_value, 2) ?></span>
                                </div>
                            <?php endif; ?>

                            <?php if ($sum_return_credit > 0): ?>
                                <div class="summary-row text-green">
                                    <span>Return Item Credit</span>
                                    <span>- ₹<?= number_format($sum_return_credit, 2) ?></span>
                                </div>
                            <?php endif; ?>

                            <?php
                            $total_savings = $sum_perc_discount + $sum_free_value + $special_discount_savings + $sum_return_credit;
                            if ($total_savings > 0):
                                ?>
                                <div class="summary-row text-green fw-bold">
                                    <span>Total Savings</span>
                                    <span>- ₹<?= number_format($total_savings, 2) ?></span>
                                </div>
                            <?php endif; ?>

                            <div class="summary-total">
                                <span>Amount Payable</span>
                                <span>₹<?= number_format($net_total, 2) ?></span>
                            </div>
                        </div>
                    </div>

                    <!-- Amount in words -->
                    <div class="amount-words-box">
                        Amount In Words: <span style="text-transform: uppercase;"><?= getAmountInWordsView($net_total) ?></span>
                    </div>
                </div>

                <div class="invoice-footer">
                    <div class="row">
                        <div class="col-md-6 text-md-start mb-3 mb-md-0">
                            <div class="fw-bold text-primary">Thank you for your business!</div>
                            <div>Invoice generated on
                                <?php echo !empty($order['created_at']) && strtotime($order['created_at']) ? date("F d, Y h:i:s A", strtotime($order['created_at'])) : "—"; ?>
                            </div>
                        </div>
                        <div class="col-md-6 text-md-end">
                            <div>M/s Karma Bhutia</div>
                            <div>Sikkim, India</div>
                        </div>
                    </div>
                </div>
            </div>
        </div>
    </div>

    <script>
        document.addEventListener('DOMContentLoaded', function () {
            document.querySelectorAll('.btn, .btn-outline-blue, .btn-danger').forEach(btn => {
                btn.addEventListener('click', () => {
                    if (window.navigator && window.navigator.vibrate) {
                        window.navigator.vibrate(10);
                    }
                });
            });

            document.querySelectorAll('.btn, .nav-link-btn, a').forEach(el => {
                el.addEventListener('touchstart', () => { }, {
                    passive: true
                });
            });

            document.querySelectorAll('a').forEach(link => {
                link.addEventListener('click', function (e) {
                    if (this.getAttribute('href') && !this.getAttribute('href').startsWith('#')) {
                        window.scrollTo({
                            top: 0,
                            behavior: 'smooth'
                        });
                    }
                });
            });
        });
    </script>
</body>

</html>