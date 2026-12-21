<?php
/**
 * Ozie API - Retailer Checkout
 *
 * GET  /v1/retailer/checkout?action=get_summary
 * POST /v1/retailer/checkout {"action":"place_order", ...}
 *
 * Credit / COD checkout mirrors the website workflow:
 * retailer_orders -> retailer_order_details -> purchase_orders ->
 * purchase_order_items -> distributor notification.
 */

if (!defined('OZIE_API')) {
    http_response_code(403);
    header('Content-Type: application/json; charset=utf-8');
    header('X-Content-Type-Options: nosniff');
    echo '{"success":false,"message":"Direct access is not permitted.","data":null,"errors":null}';
    exit;
}

$user = require_auth();
$userId = (int)($user['id'] ?? $user['user_id'] ?? 0);
if ($userId <= 0) {
    fail('Authentication required.', 401);
}

$db = db();

$invoiceLinksFile = dirname(__DIR__, 2) . '/core/invoice_links.php';
if (is_file($invoiceLinksFile)) {
    require_once $invoiceLinksFile;
}
if (!$db instanceof mysqli) {
    fail('Database connection is unavailable.', 500);
}

// Bind parameters by reference (mysqli_stmt::bind_param requires references).
$bind = static function (mysqli_stmt $stmt, array $params): void {
    if (!$params) return;
    $types = '';
    foreach ($params as $value) {
        if (is_int($value) || is_bool($value)) {
            $types .= 'i';
        } elseif (is_float($value)) {
            $types .= 'd';
        } else {
            $types .= 's';
        }
    }
    $refs = [];
    $refs[] = &$types;
    foreach ($params as $index => $value) {
        $refs[] = &$params[$index];
    }
    if (!call_user_func_array([$stmt, 'bind_param'], $refs)) {
        throw new RuntimeException('Unable to bind checkout query parameters.');
    }
};

$queryAll = static function (string $sql, array $params = []) use ($db, $bind): array {
    $stmt = $db->prepare($sql);
    $bind($stmt, $params);
    $stmt->execute();
    $result = $stmt->get_result();
    $rows = $result ? ($result->fetch_all(MYSQLI_ASSOC) ?: []) : [];
    $stmt->close();
    return $rows;
};

$queryOne = static function (string $sql, array $params = []) use ($queryAll): ?array {
    $rows = $queryAll($sql, $params);
    return $rows[0] ?? null;
};

$execute = static function (string $sql, array $params = []) use ($db, $bind): int {
    $stmt = $db->prepare($sql);
    $bind($stmt, $params);
    $stmt->execute();
    $affected = $stmt->affected_rows;
    $stmt->close();
    return $affected;
};

$getInputValue = static function (array $input, array $nested, array $keys, $fallback = '') {
    foreach ($keys as $key) {
        if (array_key_exists($key, $input) && $input[$key] !== null && $input[$key] !== '') {
            return trim((string)$input[$key]);
        }
    }
    foreach ($keys as $key) {
        if (array_key_exists($key, $nested) && $nested[$key] !== null && $nested[$key] !== '') {
            return trim((string)$nested[$key]);
        }
    }
    return (string)$fallback;
};

$input = $_POST;
$rawBody = file_get_contents('php://input');
if ($rawBody !== false && trim($rawBody) !== '') {
    $json = json_decode($rawBody, true);
    if (is_array($json)) {
        $input = array_replace_recursive($input, $json);
    }
}

$action = strtolower(trim((string)($input['action'] ?? ($_GET['action'] ?? ''))));
if ($action === '' && strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'POST') {
    // Older app builds may omit `action` but still send the payment method with checkout data.
    if (!empty($input['place_order']) || isset($input['payment_method']) || isset($input['paymentMethod'])) {
        $action = 'place_order';
    }
}
if (in_array($action, ['checkout', 'submit', 'create_order', 'place-order'], true)) {
    $action = 'place_order';
}
if ($action === '') {
    $action = 'get_summary';
}

try {
    // A retailer account must have a corresponding retailer profile.
    $retailer = $queryOne(
        'SELECT * FROM retailer WHERE user_id = ? LIMIT 1',
        [$userId]
    );
    if (!$retailer) {
        fail('Retailer profile was not found for this account.', 404);
    }

    /**
     * Resolve the distributor exactly like the website checkout, but more defensively:
     * 1) retailer_distributor_mapping by authenticated users.id (website convention),
     * 2) also accept retailer.id for older/admin-created mapping rows,
     * 3) retailer.distributor_id (which may contain distributor.id or users.id),
     * 4) website-compatible fallback to the first active distributor account.
     * purchase_orders.distributor_id must contain distributor.users.id because the
     * distributor portal filters purchase orders by the logged-in users.id.
     */
    $resolveDistributor = static function () use ($queryOne, $userId, $retailer): array {
        $retailerId = (int)($retailer['id'] ?? 0);
        $mapping = null;

        if ($retailerId > 0 && $retailerId !== $userId) {
            $mapping = $queryOne(
                'SELECT distributor_id, retailer_id FROM retailer_distributor_mapping
                 WHERE retailer_id IN (?, ?)
                 ORDER BY CASE WHEN retailer_id = ? THEN 0 ELSE 1 END, id DESC
                 LIMIT 1',
                [$userId, $retailerId, $userId]
            );
        } else {
            // Match the website helper: it does not filter the mapping by status.
            $mapping = $queryOne(
                'SELECT distributor_id, retailer_id FROM retailer_distributor_mapping
                 WHERE retailer_id = ? ORDER BY id DESC LIMIT 1',
                [$userId]
            );
        }

        $candidates = [];
        $mappingDistributorId = (int)($mapping['distributor_id'] ?? 0);
        $profileDistributorId = (int)($retailer['distributor_id'] ?? 0);
        if ($mappingDistributorId > 0) $candidates[] = ['id' => $mappingDistributorId, 'source' => 'retailer_distributor_mapping'];
        if ($profileDistributorId > 0) $candidates[] = ['id' => $profileDistributorId, 'source' => 'retailer.distributor_id'];

        $seen = [];
        foreach ($candidates as $candidate) {
            $candidateId = (int)$candidate['id'];
            if (isset($seen[$candidateId])) continue;
            $seen[$candidateId] = true;

            $distributor = $queryOne(
                "SELECT id, user_id, name FROM distributor
                 WHERE (user_id = ? OR id = ?) AND LOWER(COALESCE(status, 'active')) = 'active'
                 ORDER BY CASE WHEN user_id = ? THEN 0 ELSE 1 END, id DESC LIMIT 1",
                [$candidateId, $candidateId, $candidateId]
            );
            if ($distributor && (int)($distributor['user_id'] ?? 0) > 0) {
                return [
                    'user_id' => (int)$distributor['user_id'],
                    'record_id' => (int)$distributor['id'],
                    'name' => trim((string)($distributor['name'] ?? '')) ?: 'Distributor',
                    'source' => $candidate['source'],
                ];
            }
        }

        // The website's getRetailerDistributor() falls back to the first distributor
        // when no explicit retailer mapping exists. Preserve that application behavior.
        $defaultDistributor = $queryOne(
            "SELECT id, user_id, name FROM distributor
             WHERE user_id > 0 AND LOWER(COALESCE(status, 'active')) = 'active'
             ORDER BY id ASC LIMIT 1"
        );
        if ($defaultDistributor && (int)($defaultDistributor['user_id'] ?? 0) > 0) {
            return [
                'user_id' => (int)$defaultDistributor['user_id'],
                'record_id' => (int)$defaultDistributor['id'],
                'name' => trim((string)($defaultDistributor['name'] ?? '')) ?: 'Distributor',
                'source' => 'website_default_distributor',
            ];
        }

        return ['user_id' => 0, 'record_id' => 0, 'name' => '', 'source' => 'none'];
    };

    // GET: checkout summary.
    if ($action === 'get_summary' || $action === 'summary') {
        $cartSummary = $queryOne(
            'SELECT COUNT(*) AS item_count, COALESCE(SUM(price * product_quantity), 0) AS total
             FROM retailer_cart WHERE user_id = ?',
            [$userId]
        ) ?? ['item_count' => 0, 'total' => 0];

        if ((int)$cartSummary['item_count'] <= 0) {
            fail('Cart is empty.', 400);
        }

        $creditLimit = (float)($retailer['credit_limit'] ?? 0);
        $currentBalance = (float)($retailer['current_balance'] ?? 0);
        $availableCredit = $creditLimit - $currentBalance;
        $summaryDistributor = $resolveDistributor();

        ok([
            'distributor_assigned' => (int)$summaryDistributor['user_id'] > 0,
            'distributor_id' => (int)$summaryDistributor['user_id'],
            'distributor_name' => $summaryDistributor['name'],
            'distributor_assignment_source' => $summaryDistributor['source'],
            'payable_amount' => round((float)$cartSummary['total'], 2),
            'credit_limit' => round($creditLimit, 2),
            'current_balance' => round($currentBalance, 2),
            'available_credit' => round($availableCredit, 2),
            'credit_duration' => (int)($retailer['credit_duration'] ?? 0),
            'billing' => [
                'address' => $retailer['address'] ?? '',
                'city' => $retailer['city'] ?? '',
                'state' => $retailer['state'] ?? '',
                'pincode' => $retailer['pincode'] ?? '',
                'contact' => $retailer['mobile'] ?? '',
                'gst' => $retailer['gst'] ?? '',
            ],
            'shipping' => [
                'name' => $retailer['name'] ?? '',
                'address' => $retailer['address'] ?? '',
                'city' => $retailer['city'] ?? '',
                'state' => $retailer['state'] ?? '',
                'pincode' => $retailer['pincode'] ?? '',
                'contact' => $retailer['mobile'] ?? '',
            ],
        ], 'Checkout summary loaded successfully.');
    }

    if ($action !== 'place_order') {
        fail('Invalid checkout action.', 400);
    }
    if (strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'POST') {
        fail('Place order requires POST.', 405);
    }

    $methodInput = trim((string)($input['payment_method'] ?? $input['paymentMethod'] ?? 'Online'));
    $methodKey = strtolower($methodInput);
    $paymentMethodMap = [
        'online' => 'Online',
        'credit' => 'Credit',
        'credit limit' => 'Credit',
        'buy now pay later' => 'Credit',
        'cash on delivery' => 'Cash on Delivery',
        'cash-on-delivery' => 'Cash on Delivery',
        'cash_on_delivery' => 'Cash on Delivery',
        'cod' => 'Cash on Delivery',
    ];
    if (!isset($paymentMethodMap[$methodKey])) {
        fail('Unsupported payment method. Use Online, Credit or Cash on Delivery.', 422);
    }
    $paymentMethod = $paymentMethodMap[$methodKey];
    $isPoOrder = in_array($paymentMethod, ['Credit', 'Cash on Delivery'], true);

    $cartItems = $queryAll(
        'SELECT rc.id AS cart_id, rc.product_id, rc.product_name AS cart_product_name,
                rc.product_quantity, rc.price, rc.is_return_claim, rc.return_id,
                p.name AS catalog_product_name, p.master_product_id
         FROM retailer_cart rc
         LEFT JOIN products p ON p.id = rc.product_id
         WHERE rc.user_id = ?
         ORDER BY rc.id ASC',
        [$userId]
    );

    if (!$cartItems) {
        fail('Cart is empty.', 400);
    }

    $normalizedItems = [];
    $total = 0.0;
    $processedReturnIds = [];
    foreach ($cartItems as $item) {
        $productId = (int)($item['product_id'] ?? 0);
        $quantity = (int)($item['product_quantity'] ?? 0);
        if ($productId <= 0 || $quantity <= 0 || empty($item['catalog_product_name'])) {
            fail('One or more cart items are invalid. Please refresh your cart and try again.', 422);
        }

        $unitPrice = (float)($item['price'] ?? 0);
        if ($unitPrice < 0) {
            fail('Invalid product price found in cart.', 422);
        }
        $lineTotal = round($unitPrice * $quantity, 2);
        $productName = trim((string)($item['cart_product_name'] ?: $item['catalog_product_name']));
        if ($productName === '') $productName = (string)$item['catalog_product_name'];

        $normalizedItems[] = [
            'product_id' => $productId,
            'product_name' => $productName,
            'quantity' => $quantity,
            'unit_price' => $unitPrice,
            'line_total' => $lineTotal,
            'master_product_id' => (int)($item['master_product_id'] ?? 0),
            'is_return_claim' => (int)($item['is_return_claim'] ?? 0),
            'return_id' => (int)($item['return_id'] ?? 0),
        ];
        $total += $lineTotal;
        if ((int)($item['is_return_claim'] ?? 0) === 1 && (int)($item['return_id'] ?? 0) > 0) {
            $processedReturnIds[] = (int)$item['return_id'];
        }
    }
    $total = round($total, 2);

    $billingInput = is_array($input['billing'] ?? null) ? $input['billing'] : [];
    $shippingInput = is_array($input['shipping'] ?? null) ? $input['shipping'] : [];

    $billAddress = $getInputValue($input, $billingInput, ['bill_address', 'billing_address', 'address'], $retailer['address'] ?? '');
    $billCity = $getInputValue($input, $billingInput, ['bill_city', 'billing_city', 'city'], $retailer['city'] ?? '');
    $billState = $getInputValue($input, $billingInput, ['bill_state', 'billing_state', 'state'], $retailer['state'] ?? '');
    $billPincode = $getInputValue($input, $billingInput, ['bill_pincode', 'billing_pincode', 'pincode'], $retailer['pincode'] ?? '');
    $billContact = $getInputValue($input, $billingInput, ['bill_contactnumber', 'bill_contact', 'billing_contact', 'contact'], $retailer['mobile'] ?? '');
    $billGst = $getInputValue($input, $billingInput, ['bill_gst', 'billing_gst', 'gst'], $retailer['gst'] ?? '');

    $shipName = $getInputValue($input, $shippingInput, ['shipping_name', 'name'], $retailer['name'] ?? 'Retailer');
    $shipAddress = $getInputValue($input, $shippingInput, ['shipping_address', 'address'], $retailer['address'] ?? '');
    $shipCity = $getInputValue($input, $shippingInput, ['shipping_city', 'city'], $retailer['city'] ?? '');
    $shipState = $getInputValue($input, $shippingInput, ['shipping_state', 'state'], $retailer['state'] ?? '');
    $shipPincode = $getInputValue($input, $shippingInput, ['shipping_pincode', 'pincode'], $retailer['pincode'] ?? '');
    $shipContact = $getInputValue($input, $shippingInput, ['shipping_contact', 'contact'], $retailer['mobile'] ?? '');

    if (trim($billContact) === '') {
        fail('Billing contact number is required.', 422);
    }

    $today = date('Y-m-d');
    $creditDays = max(0, (int)($retailer['credit_duration'] ?? 0));
    $dueDate = $isPoOrder ? date('Y-m-d', strtotime('+' . $creditDays . ' days')) : $today;
    $paymentStatus = ($paymentMethod === 'Online' || $total <= 0) ? 'Paid' : 'Pending';
    $invoiceStatus = ($paymentMethod === 'Online' || $total <= 0) ? 'Approved' : 'Pending Approval';

    // Use the website's retailer-code-derived PO / invoice number convention.
    $retailerCode = trim((string)($retailer['retailer_code'] ?? ''));
    $firstChar = strtoupper(substr($retailerCode, 0, 1));
    $zoneMap = [
        '1' => 'N', '2' => 'S', '3' => 'E', '4' => 'W', '5' => 'C',
        '6' => 'N', '7' => 'S', '8' => 'E', '9' => 'W', '0' => 'C',
        'N' => 'N', 'S' => 'S', 'E' => 'E', 'W' => 'W', 'C' => 'C',
        'A' => 'N', 'B' => 'S', 'D' => 'E', 'F' => 'W', 'G' => 'C',
    ];
    $zone = $zoneMap[$firstChar] ?? 'X';
    $retailerDigits = preg_replace('/\D+/', '', $retailerCode) ?? '';
    $last4 = strlen($retailerDigits) >= 4 ? substr($retailerDigits, -4) : str_pad($retailerDigits, 4, '0', STR_PAD_LEFT);

    $generateNumber = static function (string $prefix, string $zone, string $last4, string $table, string $column) use ($queryOne): string {
        $pattern = $prefix . '-' . $zone . '-' . $last4 . '-%';
        // The web checkout checks both the document table and retailer_orders.invoice_number.
        $checkTables = $prefix === 'INV'
            ? [['invoices', 'invoice_number'], ['retailer_orders', 'invoice_number']]
            : [['purchase_orders', 'po_number'], ['retailer_orders', 'invoice_number']];
        $sequence = 11;
        foreach ($checkTables as [$checkTable, $checkColumn]) {
            $lastRow = $queryOne("SELECT {$checkColumn} AS document_number FROM {$checkTable} WHERE {$checkColumn} LIKE ? ORDER BY id DESC LIMIT 1", [$pattern]);
            if ($lastRow && !empty($lastRow['document_number'])) {
                $parts = explode('-', (string)$lastRow['document_number']);
                $sequence = max($sequence, ((int)end($parts)) + 1);
            }
        }
        for ($attempt = 0; $attempt < 5000; $attempt++, $sequence++) {
            $candidate = $prefix . '-' . $zone . '-' . $last4 . '-' . str_pad((string)$sequence, 5, '0', STR_PAD_LEFT);
            $exists = false;
            foreach ($checkTables as [$checkTable, $checkColumn]) {
                if ($queryOne("SELECT id FROM {$checkTable} WHERE {$checkColumn} = ? LIMIT 1", [$candidate])) {
                    $exists = true;
                    break;
                }
            }
            if (!$exists) return $candidate;
        }
        throw new RuntimeException('Unable to generate a unique checkout document number.');
    };

    $documentNumber = $isPoOrder
        ? $generateNumber('PO', $zone, $last4, 'purchase_orders', 'po_number')
        : $generateNumber('INV', $zone, $last4, 'invoices', 'invoice_number');

    $distributorUserId = 0;
    $distributorName = 'Distributor';
    $distributorAssignmentSource = 'not_required';
    if ($isPoOrder) {
        $resolvedDistributor = $resolveDistributor();
        $distributorUserId = (int)($resolvedDistributor['user_id'] ?? 0);
        $distributorName = trim((string)($resolvedDistributor['name'] ?? '')) ?: 'Distributor';
        $distributorAssignmentSource = (string)($resolvedDistributor['source'] ?? 'none');
        if ($distributorUserId <= 0) {
            fail('No active distributor is available for this order. Please contact support.', 409);
        }
    }

    $orderId = 0;
    $purchaseOrderId = 0;
    $db->begin_transaction();
    try {
        // Create the parent retailer order. For Credit/COD, the website stores the PO number
        // in retailer_orders.invoice_number until the PO is approved and invoiced.
        $execute(
            'INSERT INTO retailer_orders (
                user_id, invoice_number, invoice_date, invoice_status, payment_status,
                payment_method, payment_date, bill_address, bill_city, bill_state,
                bill_pincode, bill_contactnumber, bill_gst, due_date, total,
                shipping_name, shipping_address, shipping_city, shipping_state,
                shipping_pincode, shipping_contact, payment_done_by, created_at
             ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NOW())',
            [
                $userId, $documentNumber, $today, $invoiceStatus, $paymentStatus,
                $paymentMethod, $today, $billAddress, $billCity, $billState,
                $billPincode, $billContact, $billGst, $dueDate, $total,
                $shipName, $shipAddress, $shipCity, $shipState,
                $shipPincode, $shipContact,
                (strtolower((string)($user['user_type'] ?? 'retailer')) === 'salesman') ? 'salesman' : 'retailer',
            ]
        );
        $orderId = (int)$db->insert_id;
        if ($orderId <= 0) {
            throw new RuntimeException('Retailer order was not created.');
        }

        // Persist every cart line and record the order ledger entry. Product stock is
        // deducted later by manufacturer approval; do not deduct it at checkout.
        foreach ($normalizedItems as $item) {
            $execute(
                'INSERT INTO retailer_order_details
                    (order_id, product_id, product_name, product_price, product_quantity, product_totalprice)
                 VALUES (?, ?, ?, ?, ?, ?)',
                [
                    $orderId, $item['product_id'], $item['product_name'],
                    $item['unit_price'], $item['quantity'], $item['line_total'],
                ]
            );

            // Do not decrement product stock here. The website manufacturer approval
            // workflow performs the final stock deduction when it completes the PO.
            // Decrementing at checkout as well would deduct the same quantity twice.

            // Ledger reporting is non-blocking, just as it is in the website checkout.
            try {
                $execute(
                    'INSERT INTO product_sales_ledger
                        (order_id, retailer_id, retailer_name, sold_product_id, sold_as_name,
                         master_product_id, quantity_sold, unit_price, total_amount, sale_date)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, NOW())',
                    [
                        (string)$orderId, $userId, (string)($retailer['name'] ?? 'Retailer'),
                        $item['product_id'], $item['product_name'],
                        $item['master_product_id'] > 0 ? $item['master_product_id'] : $item['product_id'],
                        $item['quantity'], $item['unit_price'], $item['line_total'],
                    ]
                );
            } catch (Throwable $ledgerError) {
                error_log('[ozie-api checkout] product_sales_ledger insert failed for order ' . $orderId . ': ' . $ledgerError->getMessage());
            }
        }

        if ($isPoOrder) {
            // This is the essential missing part: the distributor portal's pending PO
            // workflow reads purchase_orders + purchase_order_items, not only retailer_orders.
            $execute(
                'INSERT INTO purchase_orders
                    (po_number, order_id, retailer_id, distributor_id, total_amount,
                     payment_method, payment_status, po_status, po_date, created_at)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, NOW())',
                [
                    $documentNumber, $orderId, $userId, $distributorUserId,
                    $total, $paymentMethod, 'Pending', 'pending', $today,
                ]
            );
            $purchaseOrderId = (int)$db->insert_id;
            if ($purchaseOrderId <= 0) {
                throw new RuntimeException('Distributor purchase order was not created.');
            }

            foreach ($normalizedItems as $item) {
                $execute(
                    'INSERT INTO purchase_order_items
                        (po_id, product_id, product_name, quantity, unit_price, total_price, created_at)
                     VALUES (?, ?, ?, ?, ?, ?, NOW())',
                    [
                        $purchaseOrderId, $item['product_id'], $item['product_name'],
                        $item['quantity'], $item['unit_price'], $item['line_total'],
                    ]
                );
            }

            $retailerName = trim((string)($retailer['name'] ?? 'Retailer')) ?: 'Retailer';
            $notificationMessage = 'New PO #' . $documentNumber . ' from ' . $retailerName .
                ' (Total: ₹' . number_format($total, 2) . ') is pending your approval.';
            $execute(
                "INSERT INTO notifications (user_id, type, message, related_id, is_read, created_at)
                 VALUES (?, 'distributor', ?, ?, 0, NOW())",
                [$distributorUserId, $notificationMessage, $purchaseOrderId]
            );
        } else {
            // Online orders have a matching invoice record so the invoice/order APIs can join it.
            $userType = strtolower((string)($user['user_type'] ?? 'retailer'));
            $execute(
                'INSERT INTO invoices
                    (order_id, invoice_number, invoice_date, user_type, payment_status,
                     payment_method, subtotal, paid_amount, due_amount, created_at,
                     retailer_id, salesman_id, payment_done_by)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, NOW(), ?, NULL, ?)',
                [
                    $orderId, $documentNumber, $today, $userType, 'Paid', 'Online',
                    $total, $total, 0.00, $userId, $userType,
                ]
            );
        }

        // Mark return-replacement items as completed only after their order rows exist.
        foreach (array_unique($processedReturnIds) as $returnId) {
            $execute(
                "UPDATE returns SET claim_status = 'completed', status = 'Claimed',
                    claimed_at = COALESCE(claimed_at, NOW()), completed_at = NOW()
                 WHERE id = ? AND user_id = ?",
                [$returnId, $userId]
            );
        }

        // Do not clear the cart until every required order/PO/detail/notification insert succeeded.
        $deletedCartRows = $execute('DELETE FROM retailer_cart WHERE user_id = ?', [$userId]);
        if ($deletedCartRows <= 0) {
            throw new RuntimeException('Cart could not be cleared after order creation.');
        }

        $db->commit();
    } catch (Throwable $e) {
        try { $db->rollback(); } catch (Throwable $rollbackError) {}
        error_log('[ozie-api checkout] order creation failed for user ' . $userId . ': ' . $e->getMessage());
        fail('Order could not be completed. Your cart has been kept. Please try again or contact support.', 500);
    }

    $invoiceViewUrl = null;
    if (!$isPoOrder && function_exists('ozie_invoice_signed_view_url')) {
        $invoiceViewUrl = ozie_invoice_signed_view_url($documentNumber);
    }

    $responseData = [
        'order_id' => $documentNumber, // Keep the previous API's string order reference.
        'retailer_order_id' => $orderId,
        'document_number' => $documentNumber,
        'invoice_number' => $isPoOrder ? null : $documentNumber,
        'invoice_view_url' => $isPoOrder ? null : $invoiceViewUrl,
        'invoice_available' => !$isPoOrder && !empty($invoiceViewUrl),
        'invoice_link_expires_in_seconds' => (!$isPoOrder && !empty($invoiceViewUrl)) ? 604800 : null,
        'invoice_message' => $isPoOrder ? 'Invoice will be generated after manufacturer approval. Fetch the invoice link from retailer/orders or retailer/invoices after approval.' : null,
        'invoice_link_api' => '/ozie-api/index.php?route=v1/retailer/invoice-link&order_id=' . $orderId,
        'po_number' => $isPoOrder ? $documentNumber : null,
        'purchase_order_id' => $isPoOrder ? $purchaseOrderId : null,
        'distributor_id' => $isPoOrder ? $distributorUserId : null,
        'distributor_name' => $isPoOrder ? $distributorName : null,
        'distributor_assignment_source' => $isPoOrder ? $distributorAssignmentSource : null,
        'total' => $total,
        'payment_method' => $paymentMethod,
        'payment_status' => $paymentStatus,
        'invoice_status' => $invoiceStatus,
        'po_status' => $isPoOrder ? 'pending' : null,
        'due_date' => $dueDate,
        'distributor_notified' => $isPoOrder,
    ];

    ok(
        $responseData,
        $isPoOrder
            ? 'Order placed and purchase order sent to the assigned distributor for approval.'
            : 'Order placed successfully.'
    );
}

catch (Throwable $e) {
    error_log('[ozie-api checkout] request failed for user ' . $userId . ': ' . $e->getMessage());
    fail('Checkout request failed. Please try again.', 500);
}
