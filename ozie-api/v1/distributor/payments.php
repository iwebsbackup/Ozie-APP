<?php
/**
 * Distributor Payments API for Flutter.
 * Mirrors distributor_manage_payments.php:
 *  - DSR collection history (default view)
 *  - Invoice list/details and payment summary
 *  - Payment reconciliation (full/partial)
 *  - Reminder settings read/update
 */
require_once __DIR__ . '/../../core/distributor_mobile_helpers.php';

$ctx = dist_mobile_context();
$db = $ctx['db'];
$distId = (int)$ctx['distributor_id'];
$userId = (int)$ctx['user_id'];
$method = strtoupper((string)($_SERVER['REQUEST_METHOD'] ?? 'GET'));

function pay_default_reminder_settings(): array
{
    return [
        'morning_run_hour' => '10',
        'evening_run_hour' => '16',
        'run_frequency_mode' => 'two_times',
        'waba_template_name' => 'pending_payment_message',
        'waba_company_name' => 'Mayell & Fraser',
        'send_7_days_before' => '1',
        'send_3_days_before' => '1',
        'send_1_day_before' => '1',
        'send_on_due_date' => '1',
        'send_overdue' => '1',
        'template_7_days' => 'Your invoice payment is due in 7 days. Kindly arrange the payment on or before the due date.',
        'template_3_days' => 'Your invoice payment is due in 3 days. Kindly arrange the payment before the due date.',
        'template_1_day' => 'Your invoice payment is due tomorrow.',
        'template_due_today' => 'Your invoice payment is due today.',
        'template_overdue' => 'Our records indicate that your invoice is overdue by [days] days. Kindly arrange the outstanding payment at your earliest convenience.',
        'waba_api_key_configured' => false,
        'waba_api_key_masked' => ''
    ];
}

/** GET must never fail just because the optional reminder settings table is unavailable. */
function pay_read_reminder_settings(mysqli $db): array
{
    $settings = pay_default_reminder_settings();
    try {
        if (!dist_mobile_table_exists($db, 'reminder_settings')) return $settings;
        $cols = dist_mobile_table_columns($db, 'reminder_settings');
        if (!isset($cols['setting_key'], $cols['setting_value'])) return $settings;
        $result = $db->query('SELECT setting_key, setting_value FROM reminder_settings');
        while ($row = $result->fetch_assoc()) {
            $key = (string)$row['setting_key'];
            if ($key === 'waba_api_key') {
                $secret = (string)$row['setting_value'];
                $settings['waba_api_key_configured'] = ($secret !== '');
                $settings['waba_api_key_masked'] = ($secret !== '') ? '••••' . substr($secret, -4) : '';
                continue;
            }
            if (array_key_exists($key, $settings)) $settings[$key] = (string)$row['setting_value'];
        }
        $result->free();
    } catch (Throwable $e) {
        error_log('[ozie-api distributor payments reminder read] ' . $e->getMessage());
    }
    return $settings;
}

function pay_prepare(mysqli $db, string $sql): mysqli_stmt
{
    $stmt = $db->prepare($sql);
    if (!$stmt) throw new RuntimeException('Unable to prepare payment query.');
    return $stmt;
}

function pay_col_expr(array $cols, string $alias, string $column, string $fallback = 'NULL'): string
{
    return isset($cols[strtolower($column)]) ? $alias . '.`' . $column . '`' : $fallback;
}

function pay_bind_execute(mysqli_stmt $stmt, string $types, array $params): void
{
    if ($types !== '' && count($params) > 0) {
        $args = [$types];
        foreach ($params as $i => &$value) $args[] = &$value;
        unset($value);
        call_user_func_array([$stmt, 'bind_param'], $args);
    }
    $stmt->execute();
}

function pay_invoice_schema(mysqli $db): array
{
    $invoiceCols = dist_mobile_table_columns($db, 'invoices');
    $retailerCols = dist_mobile_table_columns($db, 'retailer');
    $missing = [];
    foreach (['id', 'retailer_id', 'payment_status'] as $required) {
        if (!isset($invoiceCols[$required])) $missing[] = 'invoices.' . $required;
    }
    foreach (['id', 'user_id'] as $required) {
        if (!isset($retailerCols[$required])) $missing[] = 'retailer.' . $required;
    }
    if ($missing) {
        error_log('[ozie-api distributor payments] Required schema missing: ' . implode(', ', $missing));
        fail('Payments database structure is incomplete. Please contact support.', 500, ['missing' => $missing]);
    }
    return [$invoiceCols, $retailerCols];
}

function pay_retailer_join(array $retailerCols): string
{
    if (isset($retailerCols['user_id'])) {
        return ' LEFT JOIN retailer r ON (r.id = i.retailer_id OR r.user_id = i.retailer_id) ';
    }
    return ' LEFT JOIN retailer r ON r.id = i.retailer_id ';
}

if ($method === 'GET') {
    [$invoiceCols, $retailerCols] = pay_invoice_schema($db);
    $scopeSql = dist_mobile_invoice_retailer_allowed_sql('i');

    $invoiceId = max(0, (int)($_GET['invoice_id'] ?? $_GET['id'] ?? 0));
    $page = max(1, (int)($_GET['page'] ?? 1));
    $route = strtolower(trim((string)($_GET['route'] ?? '')));
    $defaultView = $route === 'v1/distributor/pending-payments' ? 'pending' : 'dsr';
    $view = strtolower(trim((string)($_GET['view'] ?? $defaultView)));
    if (!in_array($view, ['dsr', 'invoices', 'pending'], true)) $view = $defaultView;
    $limit = min(100, max(1, (int)($_GET['limit'] ?? ($view === 'dsr' ? 10 : 20))));
    $offset = ($page - 1) * $limit;
    $status = strtolower(trim((string)($_GET['status'] ?? '')));
    if ($view === 'pending' && $status === '') $status = 'pending';
    $search = trim((string)($_GET['search'] ?? ''));
    $mode = strtolower(trim((string)($_GET['mode'] ?? '')));
    $collectionStatus = strtolower(trim((string)($_GET['collection_status'] ?? $status)));

    $retailerFields = [
        'retailer_name' => pay_col_expr($retailerCols, 'r', 'name', "'No Retailer Assigned'"),
        'shop_name' => pay_col_expr($retailerCols, 'r', 'shop_name'),
        'retailer_mobile' => pay_col_expr($retailerCols, 'r', 'mobile'),
        'retailer_city' => pay_col_expr($retailerCols, 'r', 'city'),
        'retailer_code' => pay_col_expr($retailerCols, 'r', 'retailer_code')
    ];
    $retailerJoin = pay_retailer_join($retailerCols);

    if ($invoiceId > 0) {
        $select = [
            'i.id',
            pay_col_expr($invoiceCols, 'i', 'order_id', '0') . ' AS order_id',
            pay_col_expr($invoiceCols, 'i', 'invoice_number') . ' AS invoice_number',
            pay_col_expr($invoiceCols, 'i', 'invoice_date') . ' AS invoice_date',
            'i.payment_status',
            pay_col_expr($invoiceCols, 'i', 'payment_method') . ' AS payment_method',
            pay_col_expr($invoiceCols, 'i', 'subtotal', '0') . ' AS subtotal',
            pay_col_expr($invoiceCols, 'i', 'paid_amount', '0') . ' AS paid_amount',
            pay_col_expr($invoiceCols, 'i', 'due_amount', '0') . ' AS due_amount',
            pay_col_expr($invoiceCols, 'i', 'due_date') . ' AS due_date',
            'i.retailer_id',
            pay_col_expr($invoiceCols, 'i', 'pdf_path') . ' AS pdf_path',
            $retailerFields['retailer_name'] . ' AS retailer_name',
            $retailerFields['shop_name'] . ' AS shop_name',
            $retailerFields['retailer_mobile'] . ' AS retailer_mobile',
            $retailerFields['retailer_city'] . ' AS retailer_city'
        ];
        $sql = 'SELECT ' . implode(', ', $select) . ' FROM invoices i ' . $retailerJoin
             . ' WHERE i.id = ? AND ' . $scopeSql . ' LIMIT 1';
        $stmt = pay_prepare($db, $sql);
        pay_bind_execute($stmt, 'iii', [$invoiceId, $distId, $distId]);
        $row = $stmt->get_result()->fetch_assoc();
        $stmt->close();
        if (!$row) fail('Invoice not found for this distributor.', 404);
        foreach (['subtotal', 'paid_amount', 'due_amount'] as $key) $row[$key] = (float)($row[$key] ?? 0);
        foreach (['id', 'order_id', 'retailer_id'] as $key) $row[$key] = (int)($row[$key] ?? 0);
        $row['invoice_pdf_url'] = !empty($row['pdf_path']) ? dist_mobile_public_url((string)$row['pdf_path']) : null;
        unset($row['pdf_path']);
        ok(['invoice' => $row], 'Payment invoice details loaded successfully.');
    }

    $where = [$scopeSql];
    $types = 'ii';
    $params = [$distId, $distId];
    if ($status === 'pending') {
        $where[] = "LOWER(COALESCE(i.payment_status,'')) IN ('pending','due')";
    } elseif (in_array($status, ['paid', 'due', 'cancelled'], true)) {
        $where[] = 'LOWER(i.payment_status) = ?';
        $types .= 's';
        $params[] = $status;
    }
    if ($search !== '') {
        $searchParts = [];
        foreach (['invoice_number'] as $field) {
            if (isset($invoiceCols[$field])) $searchParts[] = 'i.`' . $field . '` LIKE ?';
        }
        foreach (['name', 'shop_name', 'mobile', 'retailer_code'] as $field) {
            if (isset($retailerCols[$field])) $searchParts[] = 'r.`' . $field . '` LIKE ?';
        }
        if ($searchParts) {
            $where[] = '(' . implode(' OR ', $searchParts) . ')';
            $like = '%' . $search . '%';
            foreach ($searchParts as $_) { $types .= 's'; $params[] = $like; }
        }
    }
    $whereSql = implode(' AND ', $where);

    $countSql = 'SELECT COUNT(DISTINCT i.id) AS total FROM invoices i ' . $retailerJoin . ' WHERE ' . $whereSql;
    $countStmt = pay_prepare($db, $countSql);
    pay_bind_execute($countStmt, $types, $params);
    $total = (int)($countStmt->get_result()->fetch_assoc()['total'] ?? 0);
    $countStmt->close();

    $sortField = isset($invoiceCols['invoice_date']) ? 'i.invoice_date' : 'i.id';
    $select = [
        'i.id',
        pay_col_expr($invoiceCols, 'i', 'order_id', '0') . ' AS order_id',
        pay_col_expr($invoiceCols, 'i', 'invoice_number') . ' AS invoice_number',
        pay_col_expr($invoiceCols, 'i', 'invoice_date') . ' AS invoice_date',
        'i.payment_status',
        pay_col_expr($invoiceCols, 'i', 'payment_method') . ' AS payment_method',
        pay_col_expr($invoiceCols, 'i', 'subtotal', '0') . ' AS subtotal',
        pay_col_expr($invoiceCols, 'i', 'paid_amount', '0') . ' AS paid_amount',
        pay_col_expr($invoiceCols, 'i', 'due_amount', '0') . ' AS due_amount',
        pay_col_expr($invoiceCols, 'i', 'due_date') . ' AS due_date',
        'i.retailer_id',
        $retailerFields['retailer_name'] . ' AS retailer_name',
        $retailerFields['shop_name'] . ' AS shop_name',
        $retailerFields['retailer_mobile'] . ' AS retailer_mobile',
        $retailerFields['retailer_city'] . ' AS retailer_city',
        $retailerFields['retailer_code'] . ' AS retailer_code'
    ];
    $sql = 'SELECT ' . implode(', ', $select) . ' FROM invoices i ' . $retailerJoin
         . ' WHERE ' . $whereSql . ' ORDER BY ' . $sortField . ' DESC, i.id DESC LIMIT ? OFFSET ?';
    $stmt = pay_prepare($db, $sql);
    $listParams = $params;
    $listParams[] = $limit;
    $listParams[] = $offset;
    pay_bind_execute($stmt, $types . 'ii', $listParams);
    $result = $stmt->get_result();
    $invoices = [];
    while ($row = $result->fetch_assoc()) {
        $subtotal = (float)($row['subtotal'] ?? 0);
        $paid = (float)($row['paid_amount'] ?? 0);
        $due = (float)($row['due_amount'] ?? 0);
        if ($due <= 0 && $subtotal > $paid && strtolower((string)$row['payment_status']) !== 'paid') $due = max(0, $subtotal - $paid);
        if (strtolower((string)$row['payment_status']) === 'paid') $due = 0.0;
        $row['id'] = (int)$row['id'];
        $row['order_id'] = (int)($row['order_id'] ?? 0);
        $row['retailer_id'] = (int)($row['retailer_id'] ?? 0);
        $row['subtotal'] = $subtotal;
        $row['paid_amount'] = $paid;
        $row['due_amount'] = $due;
        $row['is_overdue'] = !empty($row['due_date']) && strtotime((string)$row['due_date']) < strtotime(date('Y-m-d')) && $due > 0.01;
        $row['status_label'] = $row['is_overdue'] ? 'Overdue' : ucfirst((string)$row['payment_status']);
        $invoices[] = $row;
    }
    $stmt->close();

    $subtotalExpr = isset($invoiceCols['subtotal']) ? 'COALESCE(i.subtotal,0)' : '0';
    $paidExpr = isset($invoiceCols['paid_amount']) ? 'COALESCE(i.paid_amount,0)' : '0';
    $dueExpr = isset($invoiceCols['due_amount']) ? 'COALESCE(i.due_amount,0)' : '0';
    $outstandingExpr = "CASE WHEN $dueExpr > 0 THEN $dueExpr
        WHEN $subtotalExpr > $paidExpr THEN $subtotalExpr - $paidExpr ELSE 0 END";
    $dueDateExpr = isset($invoiceCols['due_date']) ? 'i.due_date' : 'NULL';
    $isOverdueExpr = "($dueDateExpr IS NOT NULL AND $dueDateExpr <> '0000-00-00'
        AND $dueDateExpr < CURDATE() AND $outstandingExpr > 0.01)";
    $summarySql = "SELECT COALESCE(SUM($paidExpr),0) AS paid_total,
        COALESCE(SUM(CASE WHEN LOWER(COALESCE(i.payment_status,''))='paid' THEN 0
            WHEN $dueExpr > 0 THEN $dueExpr
            WHEN $subtotalExpr > $paidExpr THEN $subtotalExpr - $paidExpr ELSE 0 END),0) AS outstanding_total,
        COALESCE(SUM(CASE WHEN LOWER(COALESCE(i.payment_status,''))<>'paid'
            AND ($dueExpr > 0 OR $subtotalExpr > $paidExpr) THEN 1 ELSE 0 END),0) AS pending_invoice_count,
        COALESCE(SUM(CASE WHEN $isOverdueExpr THEN 1 ELSE 0 END),0) AS overdue_count,
        COALESCE(SUM(CASE WHEN $isOverdueExpr THEN $outstandingExpr ELSE 0 END),0) AS overdue_amount
        FROM invoices i $retailerJoin WHERE $whereSql";
    $sumStmt = pay_prepare($db, $summarySql);
    pay_bind_execute($sumStmt, $types, $params);
    $summaryRow = $sumStmt->get_result()->fetch_assoc() ?: [];
    $sumStmt->close();

    $ledger = [];
    if (dist_mobile_table_exists($db, 'payment_ledger')) {
        $ledgerCols = dist_mobile_table_columns($db, 'payment_ledger');
        $neededLedger = ['id', 'invoice_id', 'invoice_number', 'amount_paid', 'payment_mode', 'payment_date', 'reconciled_by'];
        if (count(array_intersect($neededLedger, array_keys($ledgerCols))) === count($neededLedger)) {
            $lsql = 'SELECT pl.id,pl.invoice_id,pl.invoice_number,pl.amount_paid,pl.payment_mode,pl.payment_date,pl.reconciled_by '
                  . 'FROM payment_ledger pl INNER JOIN invoices i ON i.id=pl.invoice_id WHERE ' . $scopeSql
                  . ' ORDER BY pl.payment_date DESC,pl.id DESC LIMIT 10';
            $lst = pay_prepare($db, $lsql);
            pay_bind_execute($lst, 'ii', [$distId, $distId]);
            $lr = $lst->get_result();
            while ($item = $lr->fetch_assoc()) {
                $item['id'] = (int)$item['id'];
                $item['invoice_id'] = (int)$item['invoice_id'];
                $item['amount_paid'] = (float)$item['amount_paid'];
                $ledger[] = $item;
            }
            $lst->close();
        }
    }

    // DSR collection history follows the actual website query and only runs if
    // the expected salesman_visits columns are installed.
    $collections = [];
    $collectionTotal = 0;
    $collectionAmount = 0.0;
    if (dist_mobile_table_exists($db, 'salesman_visits')) {
        $visitCols = dist_mobile_table_columns($db, 'salesman_visits');
        $requiredVisit = ['id', 'visit_purpose', 'visit_date', 'salesman_id', 'amount'];
        $hasVisitCore = count(array_intersect($requiredVisit, array_keys($visitCols))) === count($requiredVisit);
        if ($hasVisitCore) {
            $salesmanCols = dist_mobile_table_columns($db, 'salesman');
            $hasSalesman = isset($salesmanCols['id'], $salesmanCols['name']);
            $hasRetailerId = isset($visitCols['retailer_id']) && isset($retailerCols['id']);
            $hasInvoiceId = isset($visitCols['invoice_id']) && isset($invoiceCols['id']);
            $hasShopName = isset($visitCols['shop_name']);
            $hasComments = isset($visitCols['comments']);
            $hasCollectionType = isset($visitCols['collection_type']);
            $visitJoins = '';
            $salesmanNameExpr = "''";
            if ($hasSalesman) {
                $visitJoins .= ' LEFT JOIN salesman s ON s.id=sv.salesman_id ';
                $salesmanNameExpr = 's.name';
            }
            if ($hasRetailerId) $visitJoins .= ' LEFT JOIN retailer r ON r.id=sv.retailer_id ';
            if ($hasInvoiceId) $visitJoins .= ' LEFT JOIN invoices i ON i.id=sv.invoice_id ';

            $cw = ["sv.visit_purpose = 'collection'"];
            $ct = '';
            $cp = [];
            $scopeParts = [];
            if ($hasRetailerId) {
                $scopeParts[] = 'EXISTS (SELECT 1 FROM retailer r_scope WHERE r_scope.id=sv.retailer_id AND ' . dist_mobile_retailer_scope('r_scope') . ')';
                $ct .= 'ii'; $cp[] = $distId; $cp[] = $distId;
            }
            if ($hasSalesman && isset($retailerCols['salesman_id'])) {
                $scopeParts[] = 'sv.salesman_id IN (SELECT DISTINCT r2.salesman_id FROM retailer r2 WHERE ' . dist_mobile_retailer_scope('r2') . ' AND r2.salesman_id>0)';
                $ct .= 'ii'; $cp[] = $distId; $cp[] = $distId;
            }
            $profileSalesmanId = (int)($ctx['profile']['salesman_id'] ?? 0);
            if ($profileSalesmanId > 0) {
                $scopeParts[] = 'sv.salesman_id = ?';
                $ct .= 'i'; $cp[] = $profileSalesmanId;
            }
            $cw[] = $scopeParts ? '(' . implode(' OR ', $scopeParts) . ')' : '1=0';
            if ($mode !== '' && $hasCollectionType) {
                $cw[] = 'LOWER(COALESCE(sv.collection_type,\'\')) = ?';
                $ct .= 's'; $cp[] = $mode;
            }
            if ($collectionStatus === 'paid' && $hasInvoiceId) {
                $cw[] = "LOWER(COALESCE(i.payment_status,'')) = 'paid'";
            } elseif ($collectionStatus === 'pending' && $hasInvoiceId) {
                $cw[] = "(LOWER(COALESCE(i.payment_status,'')) <> 'paid' OR i.id IS NULL)";
            } elseif ($collectionStatus === 'unlinked' && $hasInvoiceId) {
                $cw[] = '(sv.invoice_id IS NULL OR sv.invoice_id=0)';
            }
            if ($search !== '') {
                $searchParts = [];
                if ($hasShopName) $searchParts[] = 'sv.shop_name LIKE ?';
                if ($hasSalesman) $searchParts[] = 's.name LIKE ?';
                $searchParts[] = 'CAST(sv.amount AS CHAR) LIKE ?';
                if ($hasComments) $searchParts[] = 'sv.comments LIKE ?';
                if ($hasRetailerId && isset($retailerCols['shop_name'])) $searchParts[] = 'r.shop_name LIKE ?';
                if ($searchParts) {
                    $cw[] = '(' . implode(' OR ', $searchParts) . ')';
                    $like = '%' . $search . '%';
                    foreach ($searchParts as $_part) { $ct .= 's'; $cp[] = $like; }
                }
            }
            $cwhere = implode(' AND ', $cw);
            $cc = pay_prepare($db, 'SELECT COUNT(*) AS total, COALESCE(SUM(sv.amount),0) AS amount_total FROM salesman_visits sv ' . $visitJoins . ' WHERE ' . $cwhere);
            pay_bind_execute($cc, $ct, $cp);
            $cr = $cc->get_result()->fetch_assoc() ?: [];
            $cc->close();
            $collectionTotal = (int)($cr['total'] ?? 0);
            $collectionAmount = (float)($cr['amount_total'] ?? 0);

            $shopExpr = ($hasRetailerId && isset($retailerCols['shop_name']) && $hasShopName)
                ? 'COALESCE(r.shop_name,sv.shop_name)'
                : (($hasRetailerId && isset($retailerCols['shop_name'])) ? 'r.shop_name' : ($hasShopName ? 'sv.shop_name' : "''"));
            $selectVisit = ['sv.*', $salesmanNameExpr . ' AS salesman_name', $shopExpr . ' AS shop_name'];
            if ($hasRetailerId) $selectVisit[] = 'r.id AS retailer_db_id';
            if ($hasInvoiceId) {
                $selectVisit[] = 'i.invoice_number AS selected_invoice_num';
                $selectVisit[] = 'i.payment_status AS target_invoice_status';
            }
            $sortVisit = isset($visitCols['visit_date']) ? 'sv.visit_date' : 'sv.id';
            $csql = 'SELECT ' . implode(', ', $selectVisit) . ' FROM salesman_visits sv ' . $visitJoins
                  . ' WHERE ' . $cwhere . ' ORDER BY ' . $sortVisit . ' DESC LIMIT ? OFFSET ?';
            $cs = pay_prepare($db, $csql);
            $visitParams = $cp;
            $visitParams[] = $limit; $visitParams[] = $offset;
            pay_bind_execute($cs, $ct . 'ii', $visitParams);
            $crs = $cs->get_result();
            while ($item = $crs->fetch_assoc()) {
                $item['id'] = (int)$item['id'];
                $item['amount'] = (float)($item['amount'] ?? 0);
                if (isset($item['retailer_db_id'])) $item['retailer_db_id'] = (int)$item['retailer_db_id'];
                if (isset($item['invoice_id'])) $item['invoice_id'] = (int)$item['invoice_id'];
                $collections[] = $item;
            }
            $cs->close();
        }
    }

    $reminderSettings = pay_read_reminder_settings($db);
    $responseData = [
        'summary' => [
            'invoice_count' => $total,
            'pending_invoice_count' => (int)($summaryRow['pending_invoice_count'] ?? 0),
            'paid_total' => round((float)($summaryRow['paid_total'] ?? 0), 2),
            'outstanding_total' => round((float)($summaryRow['outstanding_total'] ?? 0), 2),
            'overdue_count' => (int)($summaryRow['overdue_count'] ?? 0),
            'overdue_amount' => round((float)($summaryRow['overdue_amount'] ?? 0), 2),
            'field_collection_count' => $collectionTotal,
            'field_collection_total' => round($collectionAmount, 2),
            'currency' => 'INR'
        ],
        'collections' => $collections,
        'invoices' => $invoices,
        'recent_collections' => $ledger,
        'reminder_settings' => $reminderSettings,
        'pagination' => ['page' => $page, 'limit' => $limit, 'total' => $total, 'total_pages' => (int)ceil($total / max(1, $limit))],
        'collection_pagination' => ['page' => $page, 'limit' => $limit, 'total' => $collectionTotal, 'total_pages' => (int)ceil($collectionTotal / max(1, $limit))],
        'active_view' => $view,
        'permissions' => ['can_view' => true, 'can_reconcile' => true]
    ];
    if ($view === 'pending') $responseData['pending_payments'] = $invoices;
    ok($responseData, 'Distributor payment records loaded successfully.');
}

if ($method === 'POST') {
    [$invoiceCols, $retailerCols] = pay_invoice_schema($db);
    $scopeSql = dist_mobile_invoice_retailer_allowed_sql('i');
    $input = dist_mobile_input();
    $action = strtolower(dist_mobile_str($input, 'action', 'reconcile_payment'));

    if ($action === 'save_reminder_settings') {
        try {
            $db->query("CREATE TABLE IF NOT EXISTS reminder_settings (
                setting_key VARCHAR(100) PRIMARY KEY,
                setting_value TEXT NOT NULL
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");
        } catch (Throwable $e) {
            error_log('[ozie-api distributor payments reminder create] ' . $e->getMessage());
            fail('Reminder settings storage is unavailable. Please contact support.', 500);
        }
        $allowedKeys = ['morning_run_hour','evening_run_hour','run_frequency_mode','waba_api_key','waba_phone_id','waba_template_name','waba_company_name','send_7_days_before','send_3_days_before','send_1_day_before','send_on_due_date','send_overdue','template_7_days','template_3_days','template_1_day','template_due_today','template_overdue'];
        $settings = [];
        foreach ($allowedKeys as $key) {
            if (str_starts_with($key, 'send_')) $value = !empty($input[$key]) ? '1' : '0';
            elseif (!array_key_exists($key, $input)) continue;
            else $value = trim((string)$input[$key]);
            if (in_array($key, ['morning_run_hour','evening_run_hour'], true) && !preg_match('/^(?:[0-9]|1[0-9]|2[0-3])$/', $value)) fail($key . ' must be an hour from 0 to 23.', 422);
            if ($key === 'run_frequency_mode' && !in_array($value, ['one_time','two_times'], true)) fail('run_frequency_mode must be one_time or two_times.', 422);
            if ($key === 'waba_api_key' && $value === '') continue;
            if (strlen($value) > 4000) fail($key . ' is too long.', 422);
            $settings[$key] = $value;
        }
        $up = pay_prepare($db, 'INSERT INTO reminder_settings(setting_key,setting_value) VALUES(?,?) ON DUPLICATE KEY UPDATE setting_value=VALUES(setting_value)');
        foreach ($settings as $key => $value) { $up->bind_param('ss', $key, $value); $up->execute(); }
        $up->close();
        ok(['reminder_settings' => pay_read_reminder_settings($db)], 'Payment reminder settings saved successfully.');
    }

    if ($action !== 'reconcile_payment') fail('Unsupported payment action.', 422, ['action' => 'Use reconcile_payment or save_reminder_settings.']);
    foreach (['id','retailer_id','payment_status','subtotal','invoice_number'] as $required) {
        if (!isset($invoiceCols[$required])) fail('Invoice payment columns are incomplete.', 500, ['missing' => ['invoices.' . $required]]);
    }
    $invoiceId = max(0, (int)($input['invoice_id'] ?? 0));
    $payType = strtolower(dist_mobile_str($input, 'pay_type', 'full'));
    $amountInput = (float)($input['reconcile_amount'] ?? $input['amount'] ?? 0);
    $paymentMode = trim((string)($input['payment_mode'] ?? 'Cash'));
    $visitId = max(0, (int)($input['visit_id'] ?? 0));
    if ($invoiceId < 1) fail('Valid invoice_id is required.', 422);
    if (!in_array($payType, ['full', 'partial'], true)) fail('pay_type must be full or partial.', 422);
    $allowedModes = ['cash','cheque','online','online / upi','upi','bank transfer','neft','rtgs','imps'];
    if (!in_array(strtolower($paymentMode), $allowedModes, true)) fail('Unsupported payment mode.', 422, ['payment_mode' => $allowedModes]);

    $db->begin_transaction();
    try {
        $paidExpr = isset($invoiceCols['paid_amount']) ? 'i.paid_amount' : '0';
        $dueExpr = isset($invoiceCols['due_amount']) ? 'i.due_amount' : '0';
        $orderExpr = isset($invoiceCols['order_id']) ? 'i.order_id' : '0';
        $dueDateExpr = isset($invoiceCols['due_date']) ? 'i.due_date' : 'NULL';
        $sql = "SELECT i.id,$orderExpr AS order_id,i.invoice_number,i.retailer_id,i.subtotal,$paidExpr AS paid_amount,$dueExpr AS due_amount,i.payment_status,$dueDateExpr AS due_date
                FROM invoices i WHERE i.id=? AND $scopeSql LIMIT 1 FOR UPDATE";
        $st = pay_prepare($db, $sql);
        pay_bind_execute($st, 'iii', [$invoiceId, $distId, $distId]);
        $inv = $st->get_result()->fetch_assoc();
        $st->close();
        if (!$inv) throw new RuntimeException('Invoice not found for this distributor.');
        $invoiceTotal = (float)$inv['subtotal'];
        $currentPaid = (float)$inv['paid_amount'];
        $currentDue = (float)$inv['due_amount'];
        if ($currentDue <= 0 && $invoiceTotal > $currentPaid) $currentDue = $invoiceTotal - $currentPaid;
        if (strtolower((string)$inv['payment_status']) === 'cancelled') throw new RuntimeException('Cancelled invoices cannot be reconciled.');
        if (strtolower((string)$inv['payment_status']) === 'paid' || $currentDue <= 0.01 || $currentPaid >= $invoiceTotal - 0.01) throw new RuntimeException('This invoice is already paid in full.');
        if ($invoiceTotal <= 0) throw new RuntimeException('Invoice total is invalid.');
        if ($payType === 'full') {
            $received = round($invoiceTotal - $currentPaid, 2);
            $newPaid = $invoiceTotal; $newDue = 0.0; $newStatus = 'paid';
        } else {
            if ($amountInput <= 0 || $amountInput > $currentDue + 0.001) throw new RuntimeException('Partial amount must be greater than zero and no more than the outstanding amount.');
            $received = round($amountInput, 2);
            $newPaid = round($currentPaid + $received, 2);
            $newDue = max(0, round($currentDue - $received, 2));
            $newStatus = ($newDue <= 0.05) ? 'paid' : 'due';
        }

        $updates = ['payment_status=?'];
        $types = 's'; $values = [$newStatus];
        if (isset($invoiceCols['payment_method'])) { $updates[] = 'payment_method=?'; $types .= 's'; $values[] = $paymentMode; }
        if (isset($invoiceCols['paid_amount'])) { $updates[] = 'paid_amount=?'; $types .= 'd'; $values[] = $newPaid; }
        if (isset($invoiceCols['due_amount'])) { $updates[] = 'due_amount=?'; $types .= 'd'; $values[] = $newDue; }
        if (isset($invoiceCols['payment_done_by'])) $updates[] = "payment_done_by='retailer'";
        if (isset($invoiceCols['updated_at'])) $updates[] = 'updated_at=NOW()';
        $types .= 'i'; $values[] = $invoiceId;
        $up = pay_prepare($db, 'UPDATE invoices SET ' . implode(', ', $updates) . ' WHERE id=?');
        pay_bind_execute($up, $types, $values); $up->close();

        $orderId = (int)($inv['order_id'] ?? 0);
        if ($orderId > 0 && dist_mobile_table_exists($db, 'retailer_orders')) {
            $orderCols = dist_mobile_table_columns($db, 'retailer_orders');
            $orderUpdates = [];
            if (isset($orderCols['payment_status'])) $orderUpdates[] = "payment_status='" . ($newStatus === 'paid' ? 'Paid' : 'Partially Paid') . "'";
            if (isset($orderCols['payment_method'])) { $orderUpdates[] = 'payment_method=?'; $orderTypes = 's'; $orderParams = [$paymentMode]; }
            else { $orderTypes = ''; $orderParams = []; }
            if (isset($orderCols['payment_date'])) $orderUpdates[] = 'payment_date=CURDATE()';
            if (isset($orderCols['paid_amount'])) { $orderUpdates[] = 'paid_amount=?'; $orderTypes .= 'd'; $orderParams[] = $newPaid; }
            if (isset($orderCols['due_amount'])) { $orderUpdates[] = 'due_amount=?'; $orderTypes .= 'd'; $orderParams[] = $newDue; }
            if ($orderUpdates) {
                $orderTypes .= 'i'; $orderParams[] = $orderId;
                $ou = pay_prepare($db, 'UPDATE retailer_orders SET ' . implode(', ', $orderUpdates) . ' WHERE id=?');
                pay_bind_execute($ou, $orderTypes, $orderParams); $ou->close();
            }
        }

        $ledgerId = null;
        if (!dist_mobile_table_exists($db, 'payment_ledger')) {
            $db->query("CREATE TABLE IF NOT EXISTS payment_ledger (
                id INT AUTO_INCREMENT PRIMARY KEY,
                invoice_id INT NULL,
                invoice_number VARCHAR(100) NULL,
                amount_paid DECIMAL(12,2) NOT NULL DEFAULT 0,
                payment_mode VARCHAR(50) NULL,
                payment_date DATETIME NULL,
                reconciled_by VARCHAR(50) DEFAULT 'distributor',
                INDEX idx_payment_ledger_invoice (invoice_id)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");
        }
        $ledgerCols = dist_mobile_table_columns($db, 'payment_ledger');
        if (isset($ledgerCols['invoice_id'], $ledgerCols['invoice_number'], $ledgerCols['amount_paid'], $ledgerCols['payment_mode'], $ledgerCols['payment_date'])) {
            $ledger = pay_prepare($db, 'INSERT INTO payment_ledger(invoice_id,invoice_number,amount_paid,payment_mode,payment_date) VALUES(?,?,?,?,NOW())');
            $invoiceNo = (string)$inv['invoice_number'];
            $ledger->bind_param('isds', $invoiceId, $invoiceNo, $received, $paymentMode);
            $ledger->execute(); $ledgerId = (int)$db->insert_id; $ledger->close();
        }

        if ($visitId > 0 && dist_mobile_table_exists($db, 'salesman_visits')) {
            $visitCols = dist_mobile_table_columns($db, 'salesman_visits');
            if (isset($visitCols['id'], $visitCols['retailer_id'], $visitCols['action_feedback'])) {
                $retailerId = (int)$inv['retailer_id'];
                $v = pay_prepare($db, "UPDATE salesman_visits SET action_feedback='Payment reconciled by distributor' WHERE id=? AND retailer_id=?");
                pay_bind_execute($v, 'ii', [$visitId, $retailerId]); $v->close();
            }
        }

        if (dist_mobile_table_exists($db, 'notifications')) {
            $notificationCols = dist_mobile_table_columns($db, 'notifications');
            if (isset($notificationCols['user_id'], $notificationCols['type'], $notificationCols['message'], $notificationCols['related_id'])) {
                $rid = (int)$inv['retailer_id'];
                $r = pay_prepare($db, 'SELECT user_id FROM retailer WHERE id=? OR user_id=? LIMIT 1');
                pay_bind_execute($r, 'ii', [$rid, $rid]);
                $retailerUser = $r->get_result()->fetch_assoc(); $r->close();
                $retailerUserId = (int)($retailerUser['user_id'] ?? 0);
                if ($retailerUserId > 0) {
                    $message = $newStatus === 'paid'
                        ? 'Payment of ₹' . number_format($received, 2) . ' received for invoice ' . (string)$inv['invoice_number'] . '. Invoice is now paid.'
                        : 'Partial payment of ₹' . number_format($received, 2) . ' received for invoice ' . (string)$inv['invoice_number'] . '. Balance due: ₹' . number_format($newDue, 2);
                    $cols = ['user_id','type','message','related_id'];
                    $vals = ['?','\'payment_reconciliation\'','?','?'];
                    $ntypes = 'isi'; $nparams = [$retailerUserId, $message, $invoiceId];
                    if (isset($notificationCols['is_read'])) { $cols[] = 'is_read'; $vals[] = '0'; }
                    if (isset($notificationCols['created_at'])) { $cols[] = 'created_at'; $vals[] = 'NOW()'; }
                    $n = pay_prepare($db, 'INSERT INTO notifications(' . implode(',', $cols) . ') VALUES(' . implode(',', $vals) . ')');
                    pay_bind_execute($n, $ntypes, $nparams); $n->close();
                }
            }
        }

        $db->commit();
        ok(['invoice_id' => $invoiceId, 'invoice_number' => (string)$inv['invoice_number'], 'ledger_id' => $ledgerId,
            'payment_mode' => $paymentMode, 'amount_received' => round($received, 2), 'paid_amount' => round($newPaid, 2),
            'due_amount' => round($newDue, 2), 'payment_status' => $newStatus], 'Payment reconciled successfully.');
    } catch (Throwable $e) {
        $db->rollback();
        if ($e instanceof RuntimeException && in_array($e->getMessage(), ['Invoice not found for this distributor.', 'Cancelled invoices cannot be reconciled.', 'This invoice is already paid in full.', 'Invoice total is invalid.'], true)) {
            fail($e->getMessage(), 422);
        }
        error_log('[ozie-api distributor payments reconcile] ' . $e->getMessage());
        fail('Unable to reconcile payment. Please check server logs.', 500);
    }
}

fail('Method not allowed.', 405);
