<?php
require_once __DIR__ . '/../../core/distributor_mobile_helpers.php';
$ctx = dist_mobile_context();
$db = $ctx['db'];
$distId = (int)$ctx['distributor_id'];

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'GET') fail('Method not allowed. WhatsApp Reports is read-only.', 405);

function dist_wa_phone10($value): string {
    $digits = preg_replace('/\D+/', '', (string)$value);
    return strlen($digits) >= 10 ? substr($digits, -10) : '';
}
function dist_wa_status($raw, $direction = 'outbound'): string {
    if ($direction === 'inbound') return 'inbound';
    $s = strtolower((string)$raw);
    if (strpos($s, 'read') !== false) return 'read';
    if (strpos($s, 'deliver') !== false) return 'delivered';
    if (strpos($s, 'fail') !== false || strpos($s, 'reject') !== false || strpos($s, 'error') !== false || strpos($s, '1310') !== false || strpos($s, '1320') !== false) return 'failed';
    return 'sent';
}
function dist_wa_date_match($timestamp, $from, $to): bool {
    if (!$from && !$to) return true;
    $ts = $timestamp ? strtotime((string)$timestamp) : false;
    if (!$ts) return false;
    $day = date('Y-m-d', $ts);
    if ($from && $day < $from) return false;
    if ($to && $day > $to) return false;
    return true;
}

$statusFilter = strtolower(trim((string)($_GET['status_filter'] ?? $_GET['status'] ?? 'all')));
$channelFilter = strtolower(trim((string)($_GET['channel_filter'] ?? $_GET['channel'] ?? 'all')));
$datePreset = strtolower(trim((string)($_GET['date_preset'] ?? 'all')));
$search = trim((string)($_GET['q'] ?? $_GET['search'] ?? ''));
$page = max(1, (int)($_GET['page'] ?? 1));
$limit = min(100, max(1, (int)($_GET['limit'] ?? 15)));
$offset = ($page - 1) * $limit;

$fromDate = trim((string)($_GET['from_date'] ?? ''));
$toDate = trim((string)($_GET['to_date'] ?? ''));
$today = date('Y-m-d');
if ($datePreset === 'today') { $fromDate = $today; $toDate = $today; }
elseif ($datePreset === '7days') { $fromDate = date('Y-m-d', strtotime('-6 days')); $toDate = $today; }
elseif ($datePreset === 'this_month') { $fromDate = date('Y-m-01'); $toDate = $today; }
elseif ($datePreset !== 'custom' && $datePreset !== 'all') { $fromDate = ''; $toDate = ''; }
if ($fromDate !== '' && !preg_match('/^\d{4}-\d{2}-\d{2}$/', $fromDate)) fail('from_date must use YYYY-MM-DD.', 422);
if ($toDate !== '' && !preg_match('/^\d{4}-\d{2}-\d{2}$/', $toDate)) fail('to_date must use YYYY-MM-DD.', 422);

// Build the retailer/phone map using the same distributor assignment rules as the web report.
$retailerMap = [];
$scope = dist_mobile_retailer_scope('r');
$st = $db->prepare("SELECT r.id,r.name,r.mobile,r.distributor_id,COALESCE(u.name,CONCAT('Distributor #',r.distributor_id)) AS distributor_name FROM retailer r LEFT JOIN users u ON u.id=r.distributor_id WHERE {$scope}");
$p = [$distId,$distId]; dist_mobile_bind($st,'ii',$p); $st->execute(); $rs = $st->get_result();
while ($r = $rs->fetch_assoc()) {
    $p10 = dist_wa_phone10($r['mobile'] ?? '');
    if ($p10 !== '') $retailerMap[$p10] = ['name'=>(string)($r['name'] ?? 'Retailer'),'distributor'=>(string)($r['distributor_name'] ?? ''),'retailer_id'=>(int)$r['id']];
}
$st->close();

$campaigns = [];
if (dist_mobile_table_exists($db, 'banner_campaigns')) {
    $cr = $db->query('SELECT * FROM banner_campaigns');
    while ($row = $cr->fetch_assoc()) $campaigns[(int)($row['id'] ?? 0)] = $row;
    $cr->close();
}

$logs = [];
if (dist_mobile_table_exists($db, 'whatsapp_broadcast_history')) {
    $rows = $db->query('SELECT * FROM whatsapp_broadcast_history ORDER BY sent_at DESC LIMIT 1500');
    while ($b = $rows->fetch_assoc()) {
        $phone = (string)($b['phone'] ?? '');
        $p10 = dist_wa_phone10($phone);
        if ($p10 === '' || !isset($retailerMap[$p10])) continue;
        $timestamp = $b['sent_at'] ?? $b['created_at'] ?? null;
        if (!dist_wa_date_match($timestamp, $fromDate, $toDate)) continue;
        $cid = (int)($b['campaign_id'] ?? 0);
        $campaign = $campaigns[$cid] ?? [];
        $campaignName = (string)($campaign['campaign_name'] ?? $campaign['title'] ?? ('Campaign #' . $cid));
        $media = (string)($campaign['media_url'] ?? '');
        if ($media !== '' && !preg_match('~^https?://~i', $media)) $media = dist_mobile_public_url($media);
        $recipient = (string)($b['retailer_name'] ?? $retailerMap[$p10]['name']);
        $logs[] = [
            'id'=>(int)($b['id'] ?? 0),'campaign_id'=>$cid,'channel'=>'campaign','channel_name'=>'Marketing Campaign',
            'direction'=>'outbound','phone'=>$phone,'clean_phone'=>$p10,'name'=>$recipient,
            'distributor'=>$retailerMap[$p10]['distributor'],'subject'=>$campaignName,
            'content'=>(string)($campaign['promo_text'] ?? $campaign['promotion_text'] ?? ('Campaign message: '.$campaignName)),
            'status'=>dist_wa_status($b['status'] ?? 'sent'),'error_desc'=>in_array(dist_wa_status($b['status'] ?? 'sent'),['failed'],true) ? (string)($b['status'] ?? '') : '',
            'timestamp'=>$timestamp,'has_media'=>$media !== '', 'media_url'=>$media,'coupon_code'=>(string)($campaign['coupon_code'] ?? '')
        ];
    }
    $rows->close();
}

if (dist_mobile_table_exists($db, 'whatsapp_messages')) {
    $rows = $db->query('SELECT * FROM whatsapp_messages ORDER BY id DESC LIMIT 1500');
    while ($m = $rows->fetch_assoc()) {
        $direction = strtolower((string)($m['direction'] ?? 'outbound')) === 'inbound' ? 'inbound' : 'outbound';
        $phone = $direction === 'inbound' ? (string)($m['sender_phone'] ?? '') : (string)($m['recipient_phone'] ?? '');
        $p10 = dist_wa_phone10($phone);
        if ($p10 === '' || !isset($retailerMap[$p10])) continue;
        $timestamp = $m['message_timestamp'] ?? $m['created_at'] ?? null;
        if (!dist_wa_date_match($timestamp, $fromDate, $toDate)) continue;
        $messageBody = (string)($m['message_body'] ?? '');
        if (stripos($messageBody, 'Processing...') !== false) continue;
        $messageType = strtolower((string)($m['message_type'] ?? 'text'));
        $channel = in_array($messageType, ['voice','audio'], true) ? 'voice' : 'chat';
        $channelName = $channel === 'voice' ? 'Voice Note Order' : ($messageType === 'order' ? 'Catalog Order' : ($messageType === 'interactive' ? 'Menu Response' : 'Direct Message'));
        $logs[] = [
            'id'=>(int)($m['id'] ?? 0),'channel'=>$channel,'channel_name'=>$channelName,'direction'=>$direction,
            'phone'=>$phone,'clean_phone'=>$p10,'name'=>$retailerMap[$p10]['name'] ?: (string)($m['sender_name'] ?? 'Retailer'),
            'distributor'=>$retailerMap[$p10]['distributor'],'subject'=>$direction === 'inbound' ? 'Inbound Customer Inquiry' : 'Service Notification',
            'content'=>$messageBody !== '' ? $messageBody : 'Interactive WhatsApp Message','status'=>dist_wa_status($m['status'] ?? 'sent',$direction),
            'error_desc'=>'','timestamp'=>$timestamp,'has_media'=>false,'media_url'=>'','coupon_code'=>''
        ];
    }
    $rows->close();
}

usort($logs, function($a,$b){ return strcmp((string)($b['timestamp'] ?? ''),(string)($a['timestamp'] ?? '')); });
$totalSent = 0; $delivered = 0; $failed = 0; $inbound = 0;
foreach ($logs as $l) {
    if ($l['direction'] === 'inbound') $inbound++;
    else { $totalSent++; if ($l['status'] === 'failed') $failed++; else $delivered++; }
}
$deliveryRate = $totalSent > 0 ? round(($delivered / $totalSent) * 100, 1) : 0;

$filtered = [];
foreach ($logs as $l) {
    if ($statusFilter === 'delivered' && ($l['status'] === 'failed' || $l['direction'] === 'inbound')) continue;
    if ($statusFilter === 'failed' && $l['status'] !== 'failed') continue;
    if ($statusFilter === 'received' && $l['direction'] !== 'inbound') continue;
    if ($statusFilter === 'outbound' && $l['direction'] !== 'outbound') continue;
    if (!in_array($statusFilter, ['all','delivered','failed','received','outbound'], true)) fail('Unsupported status_filter.', 422);
    if ($channelFilter !== 'all' && $l['channel'] !== $channelFilter) continue;
    if (!in_array($channelFilter, ['all','campaign','chat','voice'], true)) fail('Unsupported channel_filter.', 422);
    if ($search !== '') {
        $haystack = strtolower((string)$l['name'].' '.(string)$l['phone'].' '.(string)$l['content'].' '.(string)$l['subject']);
        if (strpos($haystack, strtolower($search)) === false) continue;
    }
    $filtered[] = $l;
}
$total = count($filtered);
$items = array_slice($filtered, $offset, $limit);

ok([
    'summary'=>['total_messages'=>count($logs),'total_sent'=>$totalSent,'delivered'=>$delivered,'failed'=>$failed,'inbound'=>$inbound,'delivery_rate'=>$deliveryRate],
    'filters'=>['status_filter'=>$statusFilter,'channel_filter'=>$channelFilter,'date_preset'=>$datePreset,'from_date'=>$fromDate,'to_date'=>$toDate,'search'=>$search],
    'records'=>$items,'messages'=>$items,
    'pagination'=>['page'=>$page,'limit'=>$limit,'total'=>$total,'total_pages'=>(int)ceil($total/max(1,$limit))]
], 'WhatsApp report loaded successfully.');
