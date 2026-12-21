<?php
require_once __DIR__ . '/../../core/distributor_mobile_helpers.php';
$ctx = dist_mobile_context();
$db = $ctx['db'];
$distId = (int)$ctx['distributor_id'];
$profileSalesmanId = (int)($ctx['profile']['salesman_id'] ?? 0);
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'GET') fail('Method not allowed. Retailer Form History is read-only.', 405);
if (!dist_mobile_table_exists($db, 'vendor_data_sheet')) fail('Retailer form history table (vendor_data_sheet) is not available.', 503);

// Website retailer-history.php is salesman/TL-facing. For the distributor app,
// expose only forms submitted by salesmen assigned to this distributor.
$salesmanIds = [];
if ($profileSalesmanId > 0) $salesmanIds[$profileSalesmanId] = $profileSalesmanId;
$retScope = dist_mobile_retailer_scope('r');
$st = $db->prepare("SELECT DISTINCT r.salesman_id FROM retailer r WHERE {$retScope} AND r.salesman_id>0");
$p = [$distId,$distId]; dist_mobile_bind($st,'ii',$p); $st->execute(); $rs = $st->get_result();
while ($r = $rs->fetch_assoc()) { $id = (int)$r['salesman_id']; if ($id > 0) $salesmanIds[$id] = $id; }
$st->close();
if (dist_mobile_table_exists($db, 'salesman') && dist_mobile_column_exists($db, 'salesman', 'distributor_id')) {
    $st = $db->prepare('SELECT id FROM salesman WHERE distributor_id=?'); $st->bind_param('i',$distId); $st->execute(); $rs=$st->get_result();
    while ($r=$rs->fetch_assoc()) { $id=(int)$r['id']; if($id>0)$salesmanIds[$id]=$id; }
    $st->close();
}
$salesmanIds = array_values($salesmanIds);
if (!$salesmanIds) {
    ok(['forms'=>[],'retailer_forms'=>[],'summary'=>['total'=>0],'pagination'=>['page'=>1,'limit'=>15,'total'=>0,'total_pages'=>0]], 'No retailer forms are assigned to this distributor yet.');
}

$page = max(1,(int)($_GET['page'] ?? 1));
$limit = min(100,max(1,(int)($_GET['limit'] ?? 15)));
$offset = ($page-1)*$limit;
$search = trim((string)($_GET['search'] ?? ''));
$formId = max(0,(int)($_GET['form_id'] ?? $_GET['id'] ?? 0));
$placeholders = implode(',', array_fill(0,count($salesmanIds),'?'));
$where = ["v.salesman_id IN ({$placeholders})"];
$types = str_repeat('i',count($salesmanIds));
$params = $salesmanIds;
if ($search !== '') {
    $where[] = '(v.shop_name LIKE ? OR v.license_vendor_name LIKE ? OR v.contact_number LIKE ? OR v.city LIKE ?)';
    $like = '%'.$search.'%'; $types .= 'ssss'; array_push($params,$like,$like,$like,$like);
}
if ($formId > 0) { $where[]='v.id=?'; $types.='i'; $params[]=$formId; }
$whereSql = implode(' AND ',$where);

function dist_form_add_urls(array $row): array {
    $license = trim((string)($row['license_photo'] ?? ''));
    $row['license_photo_url'] = $license !== '' ? dist_mobile_public_url(str_starts_with($license,'uploads/') ? $license : 'uploads/retailers/'.$license) : null;
    $photos = $row['shop_photos'] ?? '';
    $decoded = is_string($photos) ? json_decode($photos,true) : $photos;
    $urls = [];
    if (is_array($decoded)) foreach ($decoded as $photo) {
        $photo = trim((string)$photo); if ($photo !== '') $urls[] = dist_mobile_public_url(str_starts_with($photo,'uploads/') ? $photo : 'uploads/retailers/'.$photo);
    }
    $row['shop_photo_urls'] = $urls;
    $row['id'] = (int)($row['id'] ?? 0);
    $row['salesman_id'] = (int)($row['salesman_id'] ?? 0);
    return $row;
}

if ($formId > 0) {
    $st = $db->prepare("SELECT v.* FROM vendor_data_sheet v WHERE {$whereSql} LIMIT 1");
    $p=$params; dist_mobile_bind($st,$types,$p); $st->execute(); $row=$st->get_result()->fetch_assoc(); $st->close();
    if (!$row) fail('Retailer form not found for this distributor.',404);
    ok(['form'=>dist_form_add_urls($row)], 'Retailer form details loaded successfully.');
}
$count=$db->prepare("SELECT COUNT(*) AS total FROM vendor_data_sheet v WHERE {$whereSql}");$p=$params;dist_mobile_bind($count,$types,$p);$count->execute();$total=(int)($count->get_result()->fetch_assoc()['total']??0);$count->close();
$st=$db->prepare("SELECT v.* FROM vendor_data_sheet v WHERE {$whereSql} ORDER BY v.created_at DESC,v.id DESC LIMIT ? OFFSET ?");
$p=$params;$t=$types.'ii';$p[]=$limit;$p[]=$offset;dist_mobile_bind($st,$t,$p);$st->execute();$rs=$st->get_result();$forms=[];
while($row=$rs->fetch_assoc())$forms[]=dist_form_add_urls($row);
$st->close();
ok([
    'summary'=>['total'=>$total],
    'forms'=>$forms,
    'retailer_forms'=>$forms,
    'pagination'=>['page'=>$page,'limit'=>$limit,'total'=>$total,'total_pages'=>(int)ceil($total/max(1,$limit))]
], 'Retailer form history loaded successfully.');
