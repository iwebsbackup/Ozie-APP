<?php
// ozie-api router.
define('OZIE_API', true);
require __DIR__ . '/core/bootstrap.php';

$routes = [
    // --- auth
    'POST v1/auth/login'             => 'v1/auth/login.php',
    'POST v1/auth/google'            => 'v1/auth/google.php',
    'GET  v1/auth/me'                => 'v1/auth/me.php',
    'POST v1/auth/logout'            => 'v1/auth/logout.php',
    'POST v1/auth/register'          => 'v1/auth/register.php',
    'POST v1/auth/verify-otp'        => 'v1/auth/verify_otp.php',
    'POST v1/auth/resend-otp'        => 'v1/auth/resend_otp.php',
    'POST v1/auth/forgot-password'   => 'v1/auth/forgot_password.php',
    'POST v1/auth/reset-password'    => 'v1/auth/reset_password.php',
    'POST v1/auth/change-password'   => 'v1/auth/change_password.php',
    'POST v1/auth/device-token'      => 'v1/auth/device_token.php',
    'POST v1/auth/device_token'      => 'v1/auth/device_token.php',

    // --- onboarding
    'POST v1/onboarding/verify-code' => 'v1/onboarding/verify_code.php',
    'POST v1/onboarding/inquiry'     => 'v1/onboarding/inquiry.php',
    'POST v1/onboarding/check-duplicate' => 'v1/onboarding/check_duplicate.php',
    'POST v1/onboarding/submit'      => 'v1/onboarding/submit.php',

    // --- dashboard
    'GET  v1/dashboard/retailer'     => 'v1/dashboard/retailer.php',
    'GET  v1/retailer/dashboard'     => 'v1/dashboard/retailer.php', // mobile dashboard alias
    'GET  v1/dashboard/distributor'  => 'v1/dashboard/distributor.php',
    // Distributor dashboard aliases (both naming conventions supported).
    'GET  v1/distributor/dashboard' => 'v1/dashboard/distributor.php',
    'GET  v1/distributor/dashboard-summary' => 'v1/dashboard/distributor.php',
    // --- Manage Products API (admin-product.php / manufacturer inventory management)
    'GET  v1/manage/products'       => 'v1/manage/products.php',
    'POST v1/manage/products'       => 'v1/manage/products.php',
    'GET  v1/admin/products'        => 'v1/manage/products.php',
    'POST v1/admin/products'        => 'v1/manage/products.php',
    'GET  v1/distributor/manage-products'  => 'v1/manage/products.php',
    'POST v1/distributor/manage-products' => 'v1/manage/products.php',

    // --- Distributor Order Center APIs (distributor-order-products.php workflow)
    // Catalog is read-only; it is not the same as the Manage Products API.
    'GET  v1/distributor/catalog'  => 'v1/distributor/catalog.php',
    'GET  v1/distributor/products' => 'v1/distributor/catalog.php', // legacy alias

    // Cart view/actions: GET reads the cart; POST add/update/remove/clear.
    'GET  v1/distributor/cart'     => 'v1/distributor/cart.php',
    'POST v1/distributor/cart'     => 'v1/distributor/cart.php',

    // Checkout: GET = preview, POST = create pending manufacturer order.
    'GET  v1/distributor/checkout'       => 'v1/distributor/place_order.php',
    'POST v1/distributor/checkout'      => 'v1/distributor/place_order.php',
    // Legacy aliases kept so older app builds continue to work.
    'GET  v1/distributor/place-order'    => 'v1/distributor/place_order.php',
    'POST v1/distributor/place-order'   => 'v1/distributor/place_order.php',
    'GET  v1/distributor/place_order'   => 'v1/distributor/place_order.php',
    'POST v1/distributor/place_order'  => 'v1/distributor/place_order.php',
    'GET  v1/distributor/placeorder'    => 'v1/distributor/place_order.php',
    'POST v1/distributor/placeorder'   => 'v1/distributor/place_order.php',

    // Payment lifecycle: server-side Razorpay create, verify, failure and status.
    'POST v1/distributor/payments/create'  => 'v1/distributor/payments/create.php',
    'POST v1/distributor/payments/verify'  => 'v1/distributor/payments/verify.php',
    'POST v1/distributor/payments/failure' => 'v1/distributor/payments/failure.php',
    'GET  v1/distributor/payments/status'  => 'v1/distributor/payments/status.php',

    // Singular payment aliases kept for older clients.
    'POST v1/distributor/payment/create'  => 'v1/distributor/payments/create.php',
    'POST v1/distributor/payment/verify'  => 'v1/distributor/payments/verify.php',
    'POST v1/distributor/payment/failure' => 'v1/distributor/payments/failure.php',
    'GET  v1/distributor/payment/status'  => 'v1/distributor/payments/status.php',

    // --- distributor approved orders and dispatch workflow (website: approved-orders-list.php / dispatch-orders.php)
    'GET  v1/distributor/orders'               => 'v1/distributor/orders.php',
    'GET  v1/distributor/orders/detail'         => 'v1/distributor/orders.php',
    'GET  v1/distributor/approved-orders'      => 'v1/distributor/orders.php',
    'GET  v1/distributor/dispatch'             => 'v1/distributor/dispatch.php',
    'POST v1/distributor/dispatch'             => 'v1/distributor/dispatch.php',
    'GET  v1/distributor/dispatch-orders'      => 'v1/distributor/dispatch.php',
    'POST v1/distributor/dispatch-orders'      => 'v1/distributor/dispatch.php',
    'POST v1/distributor/dispatch/confirm'     => 'v1/distributor/dispatch.php',
    'GET  v1/distributor/received-history'     => 'v1/distributor/received_history.php',
    'GET  v1/distributor/received-history/detail' => 'v1/distributor/received_history.php',

    // --- distributor profile
    'GET  v1/distributor/profile'         => 'v1/distributor/profile.php',
    'POST v1/distributor/profile'        => 'v1/distributor/profile.php',
    'GET  v1/profile/distributor'        => 'v1/distributor/profile.php',
    'POST v1/profile/distributor'        => 'v1/distributor/profile.php',
    'GET  v1/distributor/profile/get'    => 'v1/distributor/profile.php',
    'POST v1/distributor/profile/update' => 'v1/distributor/profile.php',

    // --- distributor reports
    'GET  v1/distributor/reports' => 'v1/distributor/reports.php',
    'GET  v1/distributor/report' => 'v1/distributor/reports.php',
    'GET  v1/reports/distributor' => 'v1/distributor/reports.php',
    'GET  v1/report/distributor' => 'v1/distributor/reports.php',
    'GET  v1/distributor/analytics' => 'v1/distributor/reports.php',
    'GET  v1/analytics/distributor' => 'v1/distributor/reports.php',
    'GET  v1/dashboard/distributor/reports' => 'v1/distributor/reports.php',

    // --- distributor Flutter management APIs (scoped to the authenticated distributor)
    'GET  v1/distributor/retailers'          => 'v1/distributor/retailers.php',
    'POST v1/distributor/retailers'          => 'v1/distributor/retailers.php',
    'GET  v1/distributor/manage-retailers'   => 'v1/distributor/retailers.php',
    'POST v1/distributor/manage-retailers'   => 'v1/distributor/retailers.php',
    'GET  v1/distributor/salesmen'           => 'v1/distributor/salesmen.php',
    'POST v1/distributor/salesmen'          => 'v1/distributor/salesmen.php',
    'GET  v1/distributor/manage-salesmen'    => 'v1/distributor/salesmen.php',
    'POST v1/distributor/manage-salesmen'   => 'v1/distributor/salesmen.php',
    'GET  v1/distributor/payments'            => 'v1/distributor/payments.php',
    'POST v1/distributor/payments'            => 'v1/distributor/payments.php',
    'GET  v1/distributor/pending-payments'    => 'v1/distributor/payments.php',
    'GET  v1/distributor/manage-payments'     => 'v1/distributor/payments.php',
    'POST v1/distributor/manage-payments'     => 'v1/distributor/payments.php',
    // Distributor WhatsApp reports (campaign + direct chat + voice logs).
    'GET  v1/distributor/whatsapp-reports' => 'v1/distributor/whatsapp_reports.php',
    'GET  v1/distributor/whatsapp-report'  => 'v1/distributor/whatsapp_reports.php',
    // Distributor Broadcast to Retailers (category A/B/C/D or individual).
    'GET  v1/distributor/broadcast'               => 'v1/distributor/broadcast.php',
    'POST v1/distributor/broadcast'               => 'v1/distributor/broadcast.php',
    'GET  v1/distributor/broadcast-notifications' => 'v1/distributor/broadcast.php',
    'POST v1/distributor/broadcast-notifications' => 'v1/distributor/broadcast.php',
    // Retailer registration/onboarding form history submitted by assigned salesmen.
    'GET  v1/distributor/retailer-form-history' => 'v1/distributor/retailer_form_history.php',
    'GET  v1/distributor/retailer-history'      => 'v1/distributor/retailer_form_history.php',
    // Manual invoice creation follows create_invoice.php (order + invoice + detail rows).
    'GET  v1/distributor/create-invoice' => 'v1/distributor/create_invoice.php',
    'POST v1/distributor/create-invoice' => 'v1/distributor/create_invoice.php',
    'GET  v1/distributor/create_invoice' => 'v1/distributor/create_invoice.php',
    'POST v1/distributor/create_invoice' => 'v1/distributor/create_invoice.php',
    'GET  v1/distributor/support-tickets'     => 'v1/distributor/support_tickets.php',
    'POST v1/distributor/support-tickets'     => 'v1/distributor/support_tickets.php',
    'GET  v1/distributor/support'             => 'v1/distributor/support_tickets.php',
    'POST v1/distributor/support'             => 'v1/distributor/support_tickets.php',
    'GET  v1/distributor/notifications'       => 'v1/distributor/notifications.php',
    'POST v1/distributor/notifications'       => 'v1/distributor/notifications.php',
    'GET  v1/distributor/notification'        => 'v1/distributor/notifications.php',
    'POST v1/distributor/notification'        => 'v1/distributor/notifications.php',

    // --- profile
    'GET  v1/profile/get'            => 'v1/profile/get.php',
    'POST v1/profile/update'         => 'v1/profile/update.php',

    // --- retailer
    'GET  v1/retailer/products'      => 'v1/retailer/products.php',
    'POST v1/retailer/products'      => 'v1/retailer/products.php',
    'GET  v1/retailer/review-orders' => 'v1/retailer/review_orders.php',
    'POST v1/retailer/review-orders' => 'v1/retailer/review_orders.php',
    'GET  v1/retailer/orders'        => 'v1/retailer/orders.php',
    'GET  v1/retailer/scan-order'    => 'v1/retailer/scan_order.php',
    'POST v1/retailer/scan-order'    => 'v1/retailer/scan_order.php',
    'GET  v1/retailer/loan-applications' => 'v1/retailer/loan_application.php',
    'POST v1/retailer/loan-applications' => 'v1/retailer/loan_application.php',
    'GET  v1/retailer/packing-orders'    => 'v1/retailer/packing_orders.php',
    'GET  v1/retailer/dispatch-history'  => 'v1/retailer/dispatch_history.php',
    'POST v1/retailer/dispatch-history'  => 'v1/retailer/dispatch_history.php',
    'GET  v1/retailer/received-history' => 'v1/retailer/received_history.php',
    'GET  v1/retailer/returns'          => 'v1/retailer/returns.php',
    'POST v1/retailer/returns'          => 'v1/retailer/returns.php',
    'GET  v1/retailer/schemes'          => 'v1/retailer/schemes.php',
    'GET  v1/retailer/pending-payments' => 'v1/retailer/pending_payments.php',
    'POST v1/retailer/pending-payments' => 'v1/retailer/pending_payments.php',
    'GET  v1/retailer/invoices'         => 'v1/retailer/invoices.php',
    'GET  v1/retailer/invoice-link'    => 'v1/retailer/invoice_link.php',
    'GET  retailer/invoice_view'       => 'v1/retailer/invoice_public_view.php',
    'GET  v1/retailer/invoice_view'    => 'v1/retailer/invoice_public_view.php',
    'GET  v1/retailer/reports'          => 'v1/retailer/reports.php',
    'GET  v1/retailer/ai-assistant'    => 'v1/retailer/ai_assistant.php',
    'POST v1/retailer/ai-assistant'    => 'v1/retailer/ai_assistant.php',
    'GET  v1/retailer/voice-order'     => 'v1/retailer/voice_order.php',
    'POST v1/retailer/voice-order'     => 'v1/retailer/voice_order.php',
    'GET  v1/retailer/voice_order'     => 'v1/retailer/voice_order.php',
    'POST v1/retailer/voice_order'     => 'v1/retailer/voice_order.php',
    'GET  v1/salesman/voice_order'     => 'v1/salesman/voice_order.php',
    'POST v1/salesman/voice_order'     => 'v1/salesman/voice_order.php',
    'GET  v1/salesman/voice-order'     => 'v1/salesman/voice_order.php',
    'POST v1/salesman/voice-order'     => 'v1/salesman/voice_order.php',
    'GET  v1/salesman/cart'            => 'v1/salesman/cart.php',
    'POST v1/salesman/cart'            => 'v1/salesman/cart.php',
    'GET  v1/retailer/return-history'   => 'v1/retailer/return_history.php',
    'POST v1/retailer/return-history'   => 'v1/retailer/return_history.php',
    'GET  v1/retailer/invoice-view'      => 'v1/retailer/invoice_view.php',
    'GET  v1/retailer/notifications'     => 'v1/retailer/notifications.php',
    'POST v1/retailer/notifications'     => 'v1/retailer/notifications.php',
    'GET  v1/retailer/support-tickets'   => 'v1/retailer/support_tickets.php',
    'POST v1/retailer/support-tickets'   => 'v1/retailer/support_tickets.php',
    'POST v1/salesman/retailer-forms'    => 'v1/salesman/retailer_forms.php',
    'GET  v1/profile/profile'            => 'v1/profile/profile.php',
    'POST v1/profile/profile'            => 'v1/profile/profile.php',
    'GET  v1/retailer/cart'      => 'v1/retailer/cart.php',
    'POST v1/retailer/cart'      => 'v1/retailer/cart.php',
    'GET  v1/retailer/checkout'  => 'v1/retailer/checkout.php',
    'POST v1/retailer/checkout'  => 'v1/retailer/checkout.php',
    'GET  v1/retailer/banners'   => 'v1/retailer/banners.php',
    'POST v1/retailer/banners'   => 'v1/retailer/banners.php',
    'POST v1/salesman/location'  => 'v1/salesman/location.php',
];

$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

if ($method === 'OPTIONS') {
    http_response_code(204);
    exit;
}

$route = isset($_GET['route']) && is_string($_GET['route']) ? rawurldecode($_GET['route']) : '';
$path  = trim($route, '/');
// Be tolerant of harmless case and repeated-slash differences from API clients.
$path = strtolower(trim((string)preg_replace('#/+#', '/', $path)));
$path = preg_replace('/\s+/', '', $path);
if ($path === '') {
    $path = function_exists('request_path') ? request_path() : '';
}
if ($path === 'index.php') {
    $path = '';
}

if ($path === 'v1/ping' && $method === 'GET') {
    ok(['time' => date('c'), 'php' => PHP_VERSION], 'pong');
}

$normalized = [];
foreach ($routes as $k => $file) {
    [$m, $p] = preg_split('/\s+/', $k, 2);
    $normalized[$p][$m] = $file;
}

// Compatibility fallback for distributor order routes. Some API clients or
// older app builds use underscores, compact names, or singular/plural paths.
if (!isset($normalized[$path])) {
    $compactPath = str_replace(['-', '_'], '', $path);
    $distributorOrderAliases = [
        'v1/distributor/placeorder',
        'v1/distributor/createorder',
        'v1/distributor/submitorder',
        'v1/distributor/order',
        'v1/distributor/orders',
        'v1/distributor/checkout',
        'v1/distributor/orders/create',
        'v1/distributor/order/create',
    ];
    foreach ($distributorOrderAliases as $alias) {
        if ($compactPath === str_replace(['-', '_'], '', $alias)) {
            $normalized[$path] = [
                'GET' => 'v1/distributor/place_order.php',
                'POST' => 'v1/distributor/place_order.php',
            ];
            break;
        }
    }
}

if (!isset($normalized[$path])) {
    fail('Endpoint not found. Use v1/distributor/catalog, v1/distributor/cart or v1/distributor/checkout.', 404);
}
if (!isset($normalized[$path][$method])) {
    header('Allow: ' . implode(', ', array_keys($normalized[$path])));
    fail('Method not allowed.', 405);
}

$handler = __DIR__ . '/' . $normalized[$path][$method];
if (!is_file($handler)) {
    error_log('[ozie-api] handler missing: ' . $normalized[$path][$method]);
    fail('This endpoint is not installed on the server.', 501);
}

// Keep internal exception details in server logs only. Never expose file paths,
// SQL errors, configuration values, or stack details in public API responses.
try {
    require $handler;
} catch (\Throwable $e) {
    error_log('[ozie-api] Route exception: ' . get_class($e) . ': ' . $e->getMessage() . ' @ ' . $e->getFile() . ':' . $e->getLine());
    fail('Server error. Please try again.', 500);
}
