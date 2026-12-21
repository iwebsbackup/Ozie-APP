<?php
/**
 * Retailer Dashboard API — mirrors retailer-dashboard.php mobile dashboard.
 * GET /index.php?route=v1/dashboard/retailer
 * GET /index.php?route=v1/retailer/dashboard (alias)
 *
 * Response preserves the previous dashboard keys and adds a mobile_dashboard
 * object with the exact sections/actions used by the website's mobile layout.
 */
if (!defined('OZIE_API')) {
    fail('Direct access is not permitted.', 403);
}

$user = require_auth();
$uid = (int)($user['id'] ?? $user['user_id'] ?? 0);
if ($uid <= 0) {
    fail('Invalid authenticated user.', 401);
}

$userType = strtolower(trim((string)($user['user_type'] ?? $user['role'] ?? '')));
$db = db();

/** Run a prepared SELECT safely. SQL failures are logged, never returned to clients. */
if (!function_exists('rdash_rows')) {
    function rdash_rows(mysqli $db, string $sql, array $params = []): array
    {
        try {
            $stmt = $db->prepare($sql);
            if (!$stmt) {
                throw new RuntimeException('Prepare failed: ' . $db->error);
            }
            if ($params) {
                $types = '';
                $values = [];
                foreach ($params as $value) {
                    if (is_int($value) || is_bool($value)) {
                        $types .= 'i';
                    } elseif (is_float($value)) {
                        $types .= 'd';
                    } else {
                        $types .= 's';
                    }
                    $values[] = $value;
                }
                $bind = [$types];
                foreach ($values as $i => &$value) {
                    $bind[] = &$value;
                }
                unset($value);
                if (!call_user_func_array([$stmt, 'bind_param'], $bind)) {
                    throw new RuntimeException('Parameter binding failed.');
                }
            }
            $stmt->execute();
            $result = $stmt->get_result();
            $rows = $result ? ($result->fetch_all(MYSQLI_ASSOC) ?: []) : [];
            if ($result) $result->free();
            $stmt->close();
            return $rows;
        } catch (Throwable $e) {
            error_log('[ozie-api retailer-dashboard] ' . $e->getMessage());
            return [];
        }
    }
}

if (!function_exists('rdash_one')) {
    function rdash_one(mysqli $db, string $sql, array $params = []): ?array
    {
        $rows = rdash_rows($db, $sql, $params);
        return $rows[0] ?? null;
    }
}

if (!function_exists('rdash_date')) {
    function rdash_date($value, string $format = 'd M Y'): ?string
    {
        if ($value === null || $value === '' || $value === '0000-00-00' || $value === '0000-00-00 00:00:00') {
            return null;
        }
        $timestamp = strtotime((string)$value);
        return ($timestamp !== false && $timestamp > 0) ? date($format, $timestamp) : null;
    }
}

if (!function_exists('rdash_media_url')) {
    function rdash_media_url(?string $path): string
    {
        $path = trim((string)$path);
        if ($path === '') return '';
        if (preg_match('#^https?://#i', $path)) return $path;
        $forwarded = strtolower(trim((string)($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '')));
        $isHttps = (!empty($_SERVER['HTTPS']) && strtolower((string)$_SERVER['HTTPS']) !== 'off') || $forwarded === 'https';
        $scheme = $isHttps ? 'https://' : 'http://';
        $host = (string)($_SERVER['HTTP_HOST'] ?? 'demo.orderezee.com');
        return $scheme . $host . '/' . ltrim($path, '/');
    }
}

// The website dashboard resolves retailer records only by retailer.user_id.
$ret = rdash_one($db, 'SELECT * FROM retailer WHERE user_id = ? LIMIT 1', [$uid]);
if (!$ret) {
    if ($userType !== '' && $userType !== 'retailer') {
        fail('This account is not a retailer account.', 403);
    }
    fail('Retailer profile not found.', 404);
}
if ($userType !== '' && $userType !== 'retailer') {
    fail('This account is not authorized to view the retailer dashboard.', 403);
}

$retailerId = (int)($ret['id'] ?? 0);
$retailerName = trim((string)($ret['name'] ?? ''));
if ($retailerName === '') $retailerName = trim((string)($user['name'] ?? 'Retailer'));
if ($retailerName === '') $retailerName = 'Retailer';
$firstName = preg_split('/\s+/', $retailerName)[0] ?? 'Retailer';
$retailerCategory = trim((string)($ret['category'] ?? 'D')) ?: 'D';
$retailerCode = trim((string)($ret['retailer_code'] ?? ''));
$creditLimit = (float)($ret['credit_limit'] ?? 0);
$retailerBalance = (float)($ret['current_balance'] ?? 0);
$creditDays = (int)($ret['credit_duration'] ?? 0);

$todayDate = date('Y-m-d');
$currentTimestamp = time();

// Website formula: unpaid invoice totals are the fallback if current_balance is zero.
$pendingSumRow = rdash_one($db, "
    SELECT COALESCE(SUM(ro.total), 0) AS total_amount
    FROM retailer_orders ro
    WHERE ro.user_id = ?
      AND ro.payment_status IN ('Pending','pending','Requested','requested','Due','due','Unpaid','unpaid','Partially Paid','Partial Paid','Partially paid')
      AND ro.invoice_number IS NOT NULL
      AND TRIM(ro.invoice_number) <> ''
      AND ro.invoice_number NOT LIKE 'PO%'
", [$uid]);
$pendingOrdersSum = (float)($pendingSumRow['total_amount'] ?? 0);
$currentBalance = ($retailerBalance > 0) ? $retailerBalance : $pendingOrdersSum;
$availableCredit = max(0.0, $creditLimit - $currentBalance);

// Today's Overview: the same three metrics shown in the mobile website UI.
$todayRow = rdash_one($db, "
    SELECT
        COUNT(CASE WHEN DATE(created_at) = CURDATE() THEN 1 END) AS today_orders_count,
        COALESCE(SUM(CASE WHEN DATE(created_at) = CURDATE() THEN total ELSE 0 END), 0) AS today_sales_val,
        COALESCE(SUM(CASE WHEN payment_status = 'Paid' AND DATE(updated_at) = CURDATE() THEN total ELSE 0 END), 0) AS today_paid_val
    FROM retailer_orders
    WHERE user_id = ?
", [$uid]) ?? [];
$todayOrders = (int)($todayRow['today_orders_count'] ?? 0);
$todaySales = (float)($todayRow['today_sales_val'] ?? 0);
$todayPaid = (float)($todayRow['today_paid_val'] ?? 0);

$pendingOrdersRow = rdash_one($db, "SELECT COUNT(*) AS total FROM retailer_orders WHERE user_id = ? AND invoice_status = 'Pending'", [$uid]) ?? [];
$dispatchesRow = rdash_one($db, "SELECT COUNT(*) AS total FROM retailer_orders WHERE user_id = ? AND dispatch_status IN ('Dispatched','Received')", [$uid]) ?? [];
$pendingOrdersCount = (int)($pendingOrdersRow['total'] ?? 0);
$dispatchCount = (int)($dispatchesRow['total'] ?? 0);

// Bank Credit Card tile shown in the website's desktop dashboard; retained for app parity.
$loanRow = rdash_one($db, 'SELECT status FROM loan_applications WHERE user_id = ? ORDER BY id DESC LIMIT 1', [$uid]);
$rawLoanStatus = strtolower(trim((string)($loanRow['status'] ?? '')));
if ($rawLoanStatus === 'approved') {
    $bankCardStatus = 'Active';
    $bankCardMessage = 'Bank card approved and activated for direct ordering.';
    $bankCardAction = null;
} elseif ($rawLoanStatus === 'rejected') {
    $bankCardStatus = 'Inactive';
    $bankCardMessage = 'Bank credit card is currently inactive. Apply to activate facility.';
    $bankCardAction = 'Apply for Card';
} elseif ($rawLoanStatus !== '') {
    $bankCardStatus = 'Pending';
    $bankCardMessage = 'Bank credit card application is currently under review.';
    $bankCardAction = 'Track Status';
} else {
    $bankCardStatus = 'Inactive';
    $bankCardMessage = 'Bank credit card facility is available. Apply now.';
    $bankCardAction = 'Apply for Card';
}

// Website-targeted promotional banners. No global fallback: only retailer-category targets.
$rawBanners = rdash_rows($db, "
    SELECT DISTINCT bc.*
    FROM banner_campaigns bc
    LEFT JOIN banner_targets bt ON bc.id = bt.campaign_id
    WHERE bc.status = 'active'
      AND DATE(bc.start_date) <= CURDATE()
      AND DATE(bc.end_date) >= CURDATE()
      AND bc.media_url IS NOT NULL
      AND (bt.category = ? OR bc.categories = 'All Categories')
    ORDER BY bc.id DESC
", [$retailerCategory]);
$banners = [];
foreach ($rawBanners as $banner) {
    $media = trim((string)($banner['media_url'] ?? ''));
    if ($media === '' || $media === 'uploads/interface for app.png') continue;
    $ext = strtolower(pathinfo($media, PATHINFO_EXTENSION));
    $isVideo = in_array($ext, ['mp4', 'webm', 'mov', 'avi', 'ogg'], true) || strtolower((string)($banner['media_type'] ?? '')) === 'dynamic';
    $banners[] = [
        'id' => (int)($banner['id'] ?? 0),
        'title' => (string)($banner['title'] ?? $banner['promotion_text'] ?? $banner['promo_text'] ?? 'Promotion'),
        'media_url' => rdash_media_url($media),
        'media_type' => (string)($banner['media_type'] ?? ''),
        'is_video' => $isVideo,
        'link_url' => $banner['link_url'] ?? ($banner['redirect_product'] ?? null),
        'promotion_text' => $banner['promotion_text'] ?? ($banner['promo_text'] ?? null),
        'offer_valid_until' => $banner['offer_valid_until'] ?? null
    ];
}

// Active paper schemes visible to this retailer's category.
$rawPaperSchemes = rdash_rows($db, "
    SELECT ps.*, p.name AS product_name
    FROM paper_schemes ps
    LEFT JOIN products p ON ps.product_id = p.id
    WHERE ps.status = 'active'
      AND ps.start_date <= CURDATE()
      AND ps.end_date >= CURDATE()
      AND (ps.category = 'ALL' OR FIND_IN_SET(?, ps.category))
    ORDER BY ps.id DESC
", [$retailerCategory]);
$paperSchemes = [];
$defaultGiftImage = 'https://cdn-icons-png.flaticon.com/512/4213/4213958.png';
foreach ($rawPaperSchemes as $scheme) {
    $giftImage = trim((string)($scheme['gift_image'] ?? ''));
    $paperSchemes[] = [
        'id' => (int)($scheme['id'] ?? 0),
        'title' => (string)($scheme['scheme_title'] ?? 'Special Offer'),
        'scheme_title' => (string)($scheme['scheme_title'] ?? 'Special Offer'),
        'scheme_type' => (string)($scheme['scheme_type'] ?? 'PURCHASE_BASED'),
        'product_id' => !empty($scheme['product_id']) ? (int)$scheme['product_id'] : null,
        'product_name' => (string)($scheme['product_name'] ?? 'All Products'),
        'min_quantity' => (int)($scheme['min_quantity'] ?? 0),
        'min_amount' => (float)($scheme['min_amount'] ?? 0),
        'gift_name' => (string)($scheme['gift_name'] ?? 'Free Gift'),
        'gift_image_url' => $giftImage !== '' ? rdash_media_url($giftImage) : $defaultGiftImage,
        'gift_value' => (float)($scheme['gift_value'] ?? 0),
        'valid_till' => rdash_date($scheme['end_date'] ?? null),
        'origin_type' => 'Paper Scheme'
    ];
}

// Active standard schemes: global/category schemes plus those assigned directly to this retailer.
$rawStandardSchemes = rdash_rows($db, "
    SELECT s.*, p.name AS product_name
    FROM schemes s
    LEFT JOIN products p ON s.product_id = p.id
    WHERE s.status = 'active'
      AND s.start_date <= CURDATE()
      AND s.end_date >= CURDATE()
      AND (s.category = 'ALL' OR FIND_IN_SET(?, s.category) OR s.retailer_id = ?)
    ORDER BY s.id DESC
", [$retailerCategory, $uid]);
$marqueeSchemes = [];
foreach ($paperSchemes as $scheme) {
    $marqueeSchemes[] = [
        'id' => $scheme['id'],
        'scheme_title' => $scheme['scheme_title'],
        'product_name' => $scheme['product_name'],
        'type' => 'Paper Scheme',
        'origin_type' => 'Paper Scheme'
    ];
}
foreach ($rawStandardSchemes as $scheme) {
    $marqueeSchemes[] = [
        'id' => (int)($scheme['id'] ?? 0),
        'scheme_title' => (string)($scheme['scheme_title'] ?? 'Scheme'),
        'product_name' => (string)($scheme['product_name'] ?? 'All Products'),
        'type' => 'Standard Scheme',
        'origin_type' => 'Standard Scheme',
        'scheme_type' => (string)($scheme['scheme_type'] ?? '')
    ];
}

// Invoice links use the existing signed, invoice-number-based helper.
$invoiceHelper = dirname(__DIR__, 2) . '/core/invoice_links.php';
if (is_file($invoiceHelper)) require_once $invoiceHelper;

// Latest Approved Orders panel (website desktop companion data; included for app screens too).
$rawApproved = rdash_rows($db, "
    SELECT id, invoice_number, shipping_name, total, payment_status, created_at, order_status
    FROM retailer_orders
    WHERE user_id = ? AND invoice_status = 'Approved'
    ORDER BY created_at DESC
    LIMIT 5
", [$uid]);
$latestApprovedOrders = [];
foreach ($rawApproved as $order) {
    $invoiceNumber = trim((string)($order['invoice_number'] ?? ''));
    $orderNumber = $invoiceNumber !== '' ? $invoiceNumber : ('ORD-' . (int)$order['id']);
    $invoiceUrl = null;
    if ($invoiceNumber !== '' && function_exists('ozie_invoice_signed_view_url')) {
        $invoiceUrl = ozie_invoice_signed_view_url($invoiceNumber);
    }
    $latestApprovedOrders[] = [
        'id' => (int)$order['id'],
        'order_id' => (int)$order['id'],
        'order_number' => $orderNumber,
        'invoice_number' => $invoiceNumber !== '' ? $invoiceNumber : null,
        'customer_name' => (string)($order['shipping_name'] ?? 'Customer'),
        'amount' => (float)($order['total'] ?? 0),
        'payment_status' => (string)($order['payment_status'] ?? 'Pending'),
        'order_status' => (string)($order['order_status'] ?? ''),
        'created_at' => (string)($order['created_at'] ?? ''),
        'formatted_date' => rdash_date($order['created_at'] ?? null) ?? '',
        'invoice_view_url' => $invoiceUrl,
        'web_path' => $invoiceNumber !== '' ? ('invoice_view.php?inv=' . rawurlencode($invoiceNumber)) : null
    ];
}

// Pending Payments: same invoice exclusions/order as retailer-dashboard.php.
$rawPending = rdash_rows($db, "
    SELECT ro.id, ro.invoice_number, ro.total, ro.payment_status, ro.due_date,
           ro.payment_method, ro.created_at, inv.paid_amount AS invoice_paid,
           inv.due_amount AS invoice_due, inv.subtotal AS invoice_subtotal
    FROM retailer_orders ro
    LEFT JOIN invoices inv ON ro.invoice_number = inv.invoice_number
    WHERE ro.user_id = ?
      AND ro.payment_status IN ('Pending','pending','Requested','requested','Due','due','Unpaid','unpaid','Partially Paid','Partial Paid','Partially paid')
      AND ro.invoice_number IS NOT NULL
      AND TRIM(ro.invoice_number) <> ''
      AND ro.invoice_number NOT LIKE 'PO%'
    ORDER BY
      CASE WHEN ro.due_date < CURDATE() AND ro.due_date IS NOT NULL AND ro.due_date <> '0000-00-00' THEN 0 ELSE 1 END ASC,
      ro.due_date ASC,
      ro.id DESC
    LIMIT 5
", [$uid]);
$pendingPayments = [];
foreach ($rawPending as $payment) {
    $invoiceNumber = trim((string)($payment['invoice_number'] ?? ''));
    $paymentStatus = (string)($payment['payment_status'] ?? 'Pending');
    $dueDate = $payment['due_date'] ?? null;
    $isOverdue = false;
    if (!empty($dueDate) && $dueDate !== '0000-00-00') {
        $dueTimestamp = strtotime((string)$dueDate);
        $isOverdue = $dueTimestamp !== false
            && $currentTimestamp > ($dueTimestamp + 86400)
            && !in_array(strtolower($paymentStatus), ['requested', 'paid'], true);
    }
    $paidAmount = (float)($payment['invoice_paid'] ?? 0);
    $dueAmount = (float)($payment['invoice_due'] ?? 0);
    if ($dueAmount <= 0) $dueAmount = max(0.0, (float)($payment['total'] ?? 0) - $paidAmount);
    $statusLabel = $isOverdue ? 'Overdue' : (strtolower($paymentStatus) === 'requested' ? 'Collection Requested' : 'Pending');
    $pendingPayments[] = [
        'id' => (int)$payment['id'],
        'order_id' => (int)$payment['id'],
        'invoice_number' => $invoiceNumber,
        'total' => (float)($payment['total'] ?? 0),
        'paid_amount' => $paidAmount,
        'due_amount' => $dueAmount,
        'due_date' => $dueDate,
        'due_display' => rdash_date($dueDate) ?? 'N/A',
        'is_overdue' => $isOverdue,
        'payment_status' => $paymentStatus,
        'status_label' => $statusLabel,
        'payment_method' => (string)($payment['payment_method'] ?? ''),
        'invoice_view_url' => ($invoiceNumber !== '' && function_exists('ozie_invoice_signed_view_url')) ? ozie_invoice_signed_view_url($invoiceNumber) : null
    ];
}

// Header notifications and profile image match header.php's mobile top bar.
$notificationWhere = "(n.type = 'retailer' OR n.type IN ('loan_application','vendor_submission','vendor_reviewed','stock_transfer','distributor','manufacturer','salesman','sales_team_leader','manufacturer_vendor_approval','brand','bank','profile_update','support_ticket','ticket','issue','support','voice_order','cart_reminder','voice_reminder','po','order','return','scheme','general') OR n.type = '' OR n.type IS NULL)
    AND n.user_id IN (?, 0)
    AND n.type <> 'loan_application'
    AND n.message NOT LIKE '%Bank Loan%'
    AND n.message NOT LIKE '%loan application%'
    AND n.message NOT LIKE '%placed by distributor%'
    AND n.message NOT LIKE '%New Purchase Order #MO-%'
    AND n.message NOT LIKE '%New Paid Invoice #INV-%'
    AND n.message NOT LIKE '%#MO-%'
    AND n.message NOT LIKE '%approved PO #%'
    AND n.message NOT LIKE 'Distributor approved paper scheme order%'
    AND n.message NOT LIKE 'Manufacturer gave Final Approval for paper scheme order%'
    AND n.message NOT LIKE 'Manufacturer REJECTED paper scheme order%'";
$notificationCountRow = rdash_one($db, "SELECT COUNT(DISTINCT n.id) AS total FROM notifications n WHERE $notificationWhere AND n.is_read = 0", [$uid]) ?? [];
$notificationRows = rdash_rows($db, "SELECT n.id, n.type, n.message, n.related_id, n.is_read, n.created_at FROM notifications n WHERE $notificationWhere ORDER BY n.id DESC LIMIT 3", [$uid]);
$latestPopup = rdash_one($db, "SELECT n.message, n.created_at FROM notifications n WHERE $notificationWhere ORDER BY n.id DESC LIMIT 1", [$uid]);
$notifications = [];
foreach ($notificationRows as $notification) {
    $notifications[] = [
        'id' => (int)$notification['id'],
        'type' => (string)($notification['type'] ?? ''),
        'message' => (string)($notification['message'] ?? ''),
        'related_id' => isset($notification['related_id']) ? (int)$notification['related_id'] : null,
        'is_read' => (bool)($notification['is_read'] ?? false),
        'created_at' => (string)($notification['created_at'] ?? ''),
        'formatted_date' => rdash_date($notification['created_at'] ?? null, 'd M, h:i A') ?? ''
    ];
}
$notificationCount = (int)($notificationCountRow['total'] ?? 0);

// Resolve retailer photo exactly like header.php: uploads/<photo> or an avatar fallback.
$photoPath = trim((string)($ret['photo'] ?? ''));
if ($photoPath !== '' && !preg_match('#^https?://#i', $photoPath)) {
    if (strpos($photoPath, '/') === false) $photoPath = 'uploads/' . $photoPath;
}
$avatarUrl = 'https://ui-avatars.com/api/?name=' . rawurlencode($retailerName) . '&background=1677FF&color=fff&bold=true';
$profilePhotoUrl = $photoPath !== '' ? rdash_media_url($photoPath) : $avatarUrl;

// The six exact action tiles rendered in the website's mobile retailer dashboard.
$quickActions = [
    ['key' => 'catalog', 'title' => 'Catalog', 'subtitle' => 'Browse Products', 'icon' => 'building-store', 'screen' => 'catalog', 'route' => 'admin-manage-categories.php', 'web_path' => 'admin-manage-categories.php'],
    ['key' => 'orders', 'title' => 'Orders', 'subtitle' => 'Track & Review', 'icon' => 'shopping-cart', 'screen' => 'orders', 'route' => 'view-orders.php', 'web_path' => 'view-orders.php'],
    ['key' => 'reports', 'title' => 'Reports', 'subtitle' => 'Sales & Analytics', 'icon' => 'chart-bar', 'screen' => 'reports', 'route' => 'retailer-report.php', 'web_path' => 'retailer-report.php'],
    ['key' => 'payments', 'title' => 'Payments', 'subtitle' => 'Pay & Dues', 'icon' => 'credit-card', 'screen' => 'payments', 'route' => 'pending-payment.php', 'web_path' => 'pending-payment.php'],
    ['key' => 'create_order', 'title' => 'Create Order', 'subtitle' => 'AI & Scan Upload', 'icon' => 'camera-plus', 'screen' => 'create_order', 'route' => 'ai-create-order.php', 'web_path' => 'ai-create-order.php'],
    ['key' => 'returns', 'title' => 'Report', 'subtitle' => 'Returns Report', 'icon' => 'report', 'screen' => 'returns', 'route' => 'retailer-returns.php', 'web_path' => 'retailer-returns.php']
];

$todayOverview = [
    'date' => date('d M Y'),
    'orders' => $todayOrders,
    'sales' => $todaySales,
    'due_pay' => $currentBalance,
    // Previous dashboard property names retained for app compatibility.
    'today_orders_count' => $todayOrders,
    'today_sales_amount' => $todaySales,
    'today_paid_amount' => $todayPaid,
    'due_pay_amount' => $currentBalance,
    'currency' => 'INR'
];

$voicePromo = [
    'badge' => 'AI VOICE ORDERING',
    'title' => 'Order Fast with AI Voice Agent!',
    'subtitle' => 'Speak naturally to place orders in seconds',
    'cta_label' => 'Explore',
    'image_url' => rdash_media_url('uploads/interface for app.png'),
    'action' => [
        'type' => 'open_voice_assistant',
        'handler' => 'openVoiceOrderMobile',
        'web_fallback' => 'ai-create-order.php'
    ],
    'action_route' => 'ai-create-order.php'
];

// Website mobile bottom navigation: Home | Schemes | Voice | Invoices | Profile.
$bottomNavigation = [
    ['key' => 'home', 'title' => 'Home', 'icon' => 'home', 'web_path' => 'retailer-dashboard.php', 'screen' => 'dashboard'],
    ['key' => 'schemes', 'title' => 'Schemes', 'icon' => 'discount-2', 'web_path' => 'retailer-schemes.php', 'screen' => 'schemes'],
    ['key' => 'voice', 'title' => 'Voice', 'icon' => 'microphone', 'web_path' => null, 'screen' => 'voice_assistant', 'is_center_action' => true, 'action' => 'openVoiceOrderMobile'],
    ['key' => 'invoices', 'title' => 'Invoices', 'icon' => 'file-invoice', 'web_path' => 'retailer-invoices.php', 'screen' => 'invoices'],
    ['key' => 'profile', 'title' => 'Profile', 'icon' => 'user-circle', 'web_path' => 'profile.php', 'screen' => 'profile', 'is_profile' => true, 'photo_url' => $profilePhotoUrl, 'profile_code' => $retailerCode]
];

$greeting = [
    'first_name' => $firstName,
    'full_name' => $retailerName,
    'title' => "Hello {$firstName} 👋",
    'subtitle' => 'Tracking today’s orders and business, moving towards growth.'
];

// Exact mobile ordering requested by the retailer app:
// six action cards -> Today's Overview -> fixed bottom navigation.
// Greeting remains a separate header element above the cards, matching the website.
$mobileDashboard = [
    'layout_version' => 'retailer-mobile-v2',
    'render_order' => ['quick_actions', 'today_overview', 'bottom_navigation'],
    'sections' => ['quick_actions', 'today_overview', 'bottom_navigation'],
    'greeting' => $greeting,
    'quick_actions' => $quickActions,
    'quick_actions_layout' => [
        'title' => 'Quick Actions',
        'card_count' => count($quickActions),
        'columns' => ['mobile_under_480px' => 2, 'mobile_480_to_767px' => 3],
        'gap_px' => 10,
        'card_style' => 'website_mobile_action_card'
    ],
    'today_overview' => $todayOverview,
    'bottom_navigation' => [
        'position' => 'fixed_bottom',
        'item_count' => count($bottomNavigation),
        'center_action' => 'voice',
        'items' => $bottomNavigation
    ],
    // Kept available for compatibility, but not inserted between the three
    // ordered sections above. Apps may show it in a separate promotional slot.
    'voice_order_promo' => $voicePromo,
    'render_sections' => [
        [
            'key' => 'quick_actions',
            'type' => 'action_grid',
            'title' => 'Quick Actions',
            'layout' => ['columns_mobile' => 2, 'columns_wide_mobile' => 3, 'gap_px' => 10],
            'items' => $quickActions
        ],
        [
            'key' => 'today_overview',
            'type' => 'metrics_card',
            'title' => "Today's Overview",
            'data' => $todayOverview
        ],
        [
            'key' => 'bottom_navigation',
            'type' => 'fixed_bottom_navigation',
            'items' => $bottomNavigation
        ]
    ]
];

$payload = [
    'greeting' => $greeting,
    'retailer' => [
        'id' => $uid,
        'retailer_id' => $retailerId,
        'name' => $retailerName,
        'category' => $retailerCategory,
        'retailer_code' => $retailerCode,
        'mobile' => (string)($ret['mobile'] ?? ''),
        'email' => (string)($ret['email'] ?? ($user['email'] ?? '')),
        'photo_url' => $profilePhotoUrl
    ],
    'header' => [
        'brand' => 'Ozie',
        'dashboard_path' => 'retailer-dashboard.php',
        'profile_photo_url' => $profilePhotoUrl,
        'notification_count' => $notificationCount,
        'notification_badge' => $notificationCount > 99 ? '99+' : (string)$notificationCount,
        'latest_notifications' => $notifications,
        'latest_popup_notification' => $latestPopup ? [
            'message' => (string)($latestPopup['message'] ?? ''),
            'created_at' => (string)($latestPopup['created_at'] ?? '')
        ] : null
    ],
    'credit_overview' => [
        'label' => "Anchor's Credit",
        'subtitle' => 'Manufacturer Limit',
        'anchor_credit_limit' => $creditLimit,
        'current_balance' => $currentBalance,
        'available_credit' => $availableCredit,
        'credit_duration_days' => $creditDays,
        'currency' => 'INR'
    ],
    'today_overview' => $todayOverview,
    'order_metrics' => [
        'today_orders' => $todayOrders,
        'pending_orders' => $pendingOrdersCount,
        'dispatches' => $dispatchCount
    ],
    'bank_card' => [
        'status' => $bankCardStatus,
        'is_active' => $bankCardStatus === 'Active',
        'message' => $bankCardMessage,
        'action_label' => $bankCardAction,
        'action_path' => $bankCardAction !== null ? 'apply-loan.php' : null
    ],
    'voice_order_promo' => $voicePromo,
    'banners' => $banners,
    'paper_schemes' => $paperSchemes,
    'marquee_schemes' => $marqueeSchemes,
    'latest_approved_orders' => $latestApprovedOrders,
    'latest_approved_orders_view_all_path' => 'view-orders.php?status=approved',
    'pending_payments' => $pendingPayments,
    'pending_payments_view_all_path' => 'pending-payment.php',
    'quick_actions' => $quickActions,
    'mobile_bottom_navigation' => $bottomNavigation,
    'mobile_render_order' => ['quick_actions', 'today_overview', 'mobile_bottom_navigation'],
    'mobile_dashboard' => $mobileDashboard,
    'meta' => [
        'generated_at' => date('c'),
        'timezone' => date_default_timezone_get(),
        'dashboard_source' => 'retailer-dashboard.php',
        'mobile_ui_source' => 'retailer-dashboard.php mobile view + header.php bottom navigation'
    ]
];

ok($payload, 'Retailer dashboard data loaded successfully.');
