<?php
if (!defined('OZIE_API')) {
    http_response_code(403);
    header('Content-Type: application/json; charset=utf-8');
    header('X-Content-Type-Options: nosniff');
    echo '{"success":false,"message":"Direct access is not permitted.","data":null,"errors":null}';
    exit;
}

date_default_timezone_set("Asia/Kolkata");

if (!function_exists('ok')) {
    function ok($data = null, $msg = 'OK') {
        http_response_code(200);
        header('Content-Type: application/json');
        echo json_encode(['success' => true, 'message' => $msg, 'data' => $data]);
        exit;
    }
}
if (!function_exists('fail')) {
    function fail($msg = 'Error', $code = 400) {
        http_response_code($code);
        header('Content-Type: application/json');
        echo json_encode(['success' => false, 'message' => $msg]);
        exit;
    }
}

$db = null;
if (function_exists('db')) { try { $db = db(); } catch (\Throwable $e) {} }
if (!$db && isset($GLOBALS['conn'])) $db = $GLOBALS['conn'];
if (!$db) {
    $siteRoot = dirname(__DIR__, 3);
    if (file_exists($siteRoot . '/db.php')) {
        @include_once $siteRoot . '/db.php';
        $db = $conn ?? null;
    }
}

function safe_exec($db, $sql, $params = []) {
    try {
        if ($db instanceof PDO) {
            $stmt = $db->prepare($sql);
            return $stmt->execute($params);
        }
        if ($db instanceof mysqli) {
            $esc = $sql;
            foreach ($params as $v) {
                $r = is_numeric($v) ? $v : "'" . mysqli_real_escape_string($db, (string)$v) . "'";
                $esc = preg_replace('/\?/', $r, $esc, 1);
            }
            return (bool)$db->query($esc);
        }
    } catch (\Throwable $e) {}
    return false;
}

function safe_query($db, $sql, $params = []) {
    try {
        if ($db instanceof PDO) {
            $stmt = $db->prepare($sql);
            $stmt->execute($params);
            return $stmt->fetchAll(PDO::FETCH_ASSOC) ?: [];
        }
        if ($db instanceof mysqli) {
            $esc = $sql;
            foreach ($params as $v) {
                $r = is_numeric($v) ? $v : "'" . mysqli_real_escape_string($db, (string)$v) . "'";
                $esc = preg_replace('/\?/', $r, $esc, 1);
            }
            $res = $db->query($esc);
            return $res ? $res->fetch_all(MYSQLI_ASSOC) : [];
        }
    } catch (\Throwable $e) {}
    return [];
}

function safe_one($db, $sql, $params = []) {
    $r = safe_query($db, $sql, $params);
    return $r[0] ?? null;
}

/**
 * Normalize order_id / order_ids / invoice_number(s) from request
 */
function parse_order_identifiers($input) {
    $ids = [];
    $invoices = [];

    $rawIds = $input['order_ids'] ?? ($input['order_id'] ?? null);
    if (is_string($rawIds)) {
        $rawIds = array_filter(array_map('trim', explode(',', $rawIds)));
    }
    if (is_array($rawIds)) {
        foreach ($rawIds as $val) {
            if (is_numeric($val) && (int)$val > 0) {
                $ids[] = (int)$val;
            } elseif (is_string($val) && trim($val) !== '') {
                $invoices[] = trim($val);
            }
        }
    } elseif (is_numeric($rawIds) && (int)$rawIds > 0) {
        $ids[] = (int)$rawIds;
    }

    if (!empty($input['invoice_number'])) {
        $invoices[] = trim((string)$input['invoice_number']);
    }
    if (!empty($input['invoice_numbers']) && is_array($input['invoice_numbers'])) {
        foreach ($input['invoice_numbers'] as $inv) {
            if (trim((string)$inv) !== '') $invoices[] = trim((string)$inv);
        }
    }

    return [array_values(array_unique($ids)), array_values(array_unique($invoices))];
}

/**
 * Format receipt response matching the web receipt page
 */
function build_receipt_payload($orders, $paymentMethodOverride = null, $transactionId = null) {
    $totalAmount = 0.0;
    $processedOrders = [];

    foreach ($orders as $order) {
        $total = (float)($order['total'] ?? 0);
        $totalAmount += $total;

        $processedOrders[] = [
            'id'             => (int)$order['id'],
            'invoice_number' => $order['invoice_number'] ?? '',
            'invoice_date'   => $order['invoice_date'] ?? null,
            'invoice_date_formatted' => !empty($order['invoice_date']) ? date('d M Y', strtotime($order['invoice_date'])) : '',
            'due_date'       => $order['due_date'] ?? null,
            'due_date_formatted' => !empty($order['due_date']) ? date('d M Y', strtotime($order['due_date'])) : '',
            'payment_date'   => $order['payment_date'] ?? null,
            'payment_date_formatted' => !empty($order['payment_date']) ? date('d M Y', strtotime($order['payment_date'])) : '',
            'invoice_status' => $order['invoice_status'] ?? '',
            'payment_status' => $order['payment_status'] ?? '',
            'total'          => $total,
            'payment_method' => $order['payment_method'] ?? ($paymentMethodOverride ?? ''),
            'billing' => [
                'address'        => $order['bill_address'] ?? '',
                'city'           => $order['bill_city'] ?? '',
                'state'          => $order['bill_state'] ?? '',
                'pincode'        => $order['bill_pincode'] ?? '',
                'contact_number' => $order['bill_contactnumber'] ?? '',
                'gst'            => $order['bill_gst'] ?? '',
            ],
            'shipping' => [
                'name'           => $order['shipping_name'] ?? '',
                'address'        => $order['shipping_address'] ?? '',
                'city'           => $order['shipping_city'] ?? '',
                'state'          => $order['shipping_state'] ?? '',
                'pincode'        => $order['shipping_pincode'] ?? '',
                'contact'        => $order['shipping_contact'] ?? '',
            ],
            'updated_at'           => $order['updated_at'] ?? '',
            'updated_at_formatted' => !empty($order['updated_at']) ? date('d M Y h:i A', strtotime($order['updated_at'])) : '',
        ];
    }

    $firstOrder = $orders[0] ?? null;
    $formattedDate = ($firstOrder && !empty($firstOrder['payment_date']))
        ? date('d M Y', strtotime($firstOrder['payment_date']))
        : date('d M Y');
    $formattedTime = ($firstOrder && !empty($firstOrder['updated_at']))
        ? date('h:i A', strtotime($firstOrder['updated_at']))
        : date('h:i A');

    return [
        'total_amount'     => round($totalAmount, 2),
        'order_count'      => count($processedOrders),
        'payment_method'   => $paymentMethodOverride ?: ($firstOrder['payment_method'] ?? 'Online'),
        'payment_status'   => $firstOrder['payment_status'] ?? 'Paid',
        'payment_date'     => $formattedDate,
        'payment_time'     => $formattedTime,
        'transaction_id'   => $transactionId,
        'processed_orders' => $processedOrders,
    ];
}

// ── AUTH ──
$user = require_auth();
$userId = (int)($user['id'] ?? 0);
if ($userId <= 0) fail('Auth required.', 401);

// ── INPUT PARSING ──
$input = $_POST;
$rawBody = file_get_contents('php://input');
if (!empty($rawBody)) {
    $json = json_decode($rawBody, true);
    if (is_array($json)) $input = array_merge($input, $json);
}

$action = strtolower(trim($input['action'] ?? ($_GET['action'] ?? 'verify_payment')));
[$orderIds, $invoiceNumbers] = parse_order_identifiers($input);

if (empty($orderIds) && empty($invoiceNumbers)) {
    fail('order_ids or invoice_number is required.', 400);
}

// Build dynamic WHERE clause scoped to authenticated retailer
$whereParts = [];
$whereParams = [$userId];

if (!empty($orderIds)) {
    $ph = implode(',', array_fill(0, count($orderIds), '?'));
    $whereParts[] = "id IN ($ph)";
    $whereParams = array_merge($whereParams, $orderIds);
}
if (!empty($invoiceNumbers)) {
    $ph = implode(',', array_fill(0, count($invoiceNumbers), '?'));
    $whereParts[] = "invoice_number IN ($ph)";
    $whereParams = array_merge($whereParams, $invoiceNumbers);
}
$whereSql = "user_id = ? AND (" . implode(' OR ', $whereParts) . ")";

// ── POST: VERIFY & MARK PAYMENT AS PAID ──
if ($action === 'verify_payment' || $action === 'verify') {
    $paymentMethod = trim((string)($input['payment_method'] ?? 'Online'));
    $transactionId = trim((string)($input['transaction_id'] ?? ($input['razorpay_payment_id'] ?? '')));
    $paymentDate   = date('Y-m-d');
    $now           = date('Y-m-d H:i:s');

    // Fetch matching orders for this user
    $orders = safe_query($db, "SELECT * FROM retailer_orders WHERE $whereSql ORDER BY id ASC", $whereParams);
    if (empty($orders)) {
        fail('No matching orders found for this user.', 404);
    }

    // Optional amount verification if Flutter sends paid_amount
    if (isset($input['paid_amount']) && is_numeric($input['paid_amount'])) {
        $expectedTotal = 0.0;
        foreach ($orders as $o) {
            $expectedTotal += (float)$o['total'];
        }
        if (abs($expectedTotal - (float)$input['paid_amount']) > 0.01) {
            fail('Payment amount mismatch. Expected: ' . number_format($expectedTotal, 2), 400);
        }
    }

    // Optional Razorpay signature verification (if secret & signature are provided)
    if (!empty($input['razorpay_signature']) && !empty($input['razorpay_order_id']) && !empty($input['razorpay_payment_id'])) {
        $razorpaySecret = defined('RAZORPAY_SECRET') ? RAZORPAY_SECRET : ($GLOBALS['razorpay_secret'] ?? '');
        if (!empty($razorpaySecret)) {
            $generatedSignature = hash_hmac(
                'sha256',
                $input['razorpay_order_id'] . '|' . $input['razorpay_payment_id'],
                $razorpaySecret
            );
            if (!hash_equals($generatedSignature, (string)$input['razorpay_signature'])) {
                fail('Invalid payment signature.', 400);
            }
        }
    }

    // Update orders to Paid (only if not already Paid, or update timestamps/method)
    $foundIds = array_map(fn($o) => (int)$o['id'], $orders);
    $idPh = implode(',', array_fill(0, count($foundIds), '?'));
    $updateSql = "UPDATE retailer_orders 
                  SET payment_status = 'Paid',
                      invoice_status = CASE WHEN invoice_status = 'Pending Approval' THEN 'Approved' ELSE invoice_status END,
                      payment_method = ?,
                      payment_date = ?,
                      updated_at = ?
                  WHERE user_id = ? AND id IN ($idPh)";
    $updateParams = array_merge([$paymentMethod, $paymentDate, $now, $userId], $foundIds);

    if (!safe_exec($db, $updateSql, $updateParams)) {
        fail('Failed to update payment status.', 500);
    }

    // Re-fetch updated orders for receipt response
    $updatedOrders = safe_query($db, "SELECT * FROM retailer_orders WHERE user_id = ? AND id IN ($idPh) ORDER BY id ASC", array_merge([$userId], $foundIds));

    $receipt = build_receipt_payload($updatedOrders, $paymentMethod, $transactionId ?: null);
    ok($receipt, 'Payment verified successfully.');
}

// ── GET/POST: FETCH PAYMENT RECEIPT (ALREADY PAID) ──
if ($action === 'get_receipt' || $action === 'receipt') {
    $orders = safe_query($db, "SELECT * FROM retailer_orders WHERE $whereSql ORDER BY id ASC", $whereParams);
    if (empty($orders)) {
        fail('Receipt orders not found.', 404);
    }

    $receipt = build_receipt_payload($orders);
    ok($receipt, 'Receipt fetched successfully.');
}

fail('Invalid action.', 400);