<?php
require_once __DIR__ . '/../../core/distributor_mobile_helpers.php';
$ctx = dist_mobile_context();
$db = $ctx['db'];
$distId = (int)$ctx['distributor_id'];
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

function dist_invoice_unique_number(mysqli $db, string $base): string {
    $base = trim($base) !== '' ? trim($base) : ('INV-' . date('ymd') . '-' . random_int(1000,9999));
    $candidate = $base;
    for ($i=0; $i<100; $i++) {
        $st = $db->prepare("SELECT id FROM retailer_orders WHERE invoice_number=? UNION ALL SELECT id FROM invoices WHERE invoice_number=? LIMIT 1");
        $st->bind_param('ss',$candidate,$candidate); $st->execute(); $exists=$st->get_result()->fetch_assoc(); $st->close();
        if (!$exists) return $candidate;
        $candidate = $base . '-' . ($i+1);
    }
    throw new RuntimeException('Unable to generate a unique invoice number.');
}

if ($method === 'GET') {
    $scope = dist_mobile_retailer_scope('r');
    $retailerStmt = $db->prepare("SELECT r.id,r.user_id,r.name,r.shop_name,r.mobile,r.email,r.address,r.city,r.state,r.pincode,r.salesman_id,s.name AS salesman_name FROM retailer r LEFT JOIN salesman s ON s.id=r.salesman_id WHERE {$scope} ORDER BY COALESCE(r.shop_name,r.name)");
    $rp=[$distId,$distId]; dist_mobile_bind($retailerStmt,'ii',$rp); $retailerStmt->execute(); $rr=$retailerStmt->get_result(); $retailers=[];
    while($r=$rr->fetch_assoc()){
        $retailers[]=[
            'retailer_id'=>(int)$r['user_id'],'retailer_db_id'=>(int)$r['id'],'name'=>(string)$r['name'],
            'shop_name'=>(string)($r['shop_name'] ?? ''),'mobile'=>(string)($r['mobile'] ?? ''),'email'=>(string)($r['email'] ?? ''),
            'address'=>(string)($r['address'] ?? ''),'city'=>(string)($r['city'] ?? ''),'state'=>(string)($r['state'] ?? ''),
            'pincode'=>(string)($r['pincode'] ?? ''),'salesman_id'=>(int)($r['salesman_id'] ?? 0),'salesman_name'=>(string)($r['salesman_name'] ?? '')
        ];
    }
    $retailerStmt->close();

    $products=[];
    $productSql="SELECT id,name,COALESCE(NULLIF(billing_case,0.00),NULLIF(mrp_case,0.00),price) AS price FROM products ORDER BY name ASC";
    $pr=$db->query($productSql);
    while($r=$pr->fetch_assoc()){$products[]=['id'=>(int)$r['id'],'name'=>(string)$r['name'],'price'=>(float)$r['price']];}
    $pr->close();
    ok(['retailers'=>$retailers,'products'=>$products,'permissions'=>['can_create_invoice'=>true]],'Invoice form data loaded successfully.');
}

if ($method !== 'POST') fail('Method not allowed.',405);
$input=dist_mobile_input();
$retailerInput=max(0,(int)($input['retailer_id'] ?? 0));
if($retailerInput<1)fail('retailer_id is required. Use the retailer_id value from the GET response.',422);
$scope=dist_mobile_retailer_scope('r');
$st=$db->prepare("SELECT r.* FROM retailer r WHERE (r.user_id=? OR r.id=?) AND {$scope} LIMIT 1");
$p=[$retailerInput,$retailerInput,$distId,$distId];dist_mobile_bind($st,'iiii',$p);$st->execute();$retailer=$st->get_result()->fetch_assoc();$st->close();
if(!$retailer)fail('Selected retailer does not belong to this distributor.',403);
$retailerUserId=(int)$retailer['user_id'];
$salesmanId=max(0,(int)($input['salesman_id'] ?? $retailer['salesman_id'] ?? 0));
if($salesmanId>0){
    $v=$db->prepare('SELECT id FROM salesman WHERE id=? LIMIT 1');$v->bind_param('i',$salesmanId);$v->execute();$exists=$v->get_result()->fetch_assoc();$v->close();
    if(!$exists)fail('Selected salesman was not found.',422);
}else{$salesmanId=0;}

$invoiceDate=dist_mobile_str($input,'invoice_date',date('Y-m-d'));
$dueDate=dist_mobile_str($input,'due_date');
$paymentDate=dist_mobile_str($input,'payment_date');
foreach(['invoice_date'=>$invoiceDate,'due_date'=>$dueDate,'payment_date'=>$paymentDate] as $field=>$value){if($value!==''&&!preg_match('/^\d{4}-\d{2}-\d{2}$/',$value))fail($field.' must use YYYY-MM-DD.',422);}
$paymentMethod=dist_mobile_str($input,'payment_method','Credit');
$paymentStatus=strtolower(dist_mobile_str($input,'payment_status','pending'));
if(!in_array($paymentStatus,['pending','paid','due','partially paid'],true))fail('payment_status must be pending, paid, due or partially paid.',422);
$paymentStatusOrder=ucfirst($paymentStatus);
$invoicePaymentStatus=$paymentStatus;
if(strtolower($paymentMethod)==='credit'){$paymentStatusOrder='Pending';$invoicePaymentStatus='pending';}

$billAddress=dist_mobile_str($input,'bill_address',(string)($retailer['address']??''));
$billCity=dist_mobile_str($input,'bill_city',(string)($retailer['city']??''));
$billState=dist_mobile_str($input,'bill_state',(string)($retailer['state']??''));
$billPincode=dist_mobile_str($input,'bill_pincode',(string)($retailer['pincode']??''));
$billContact=dist_mobile_str($input,'bill_contactnumber',(string)($retailer['mobile']??''));
$shippingName=dist_mobile_str($input,'shipping_name',(string)($retailer['shop_name']??$retailer['name']??''));
$shippingAddress=dist_mobile_str($input,'shipping_address',$billAddress);
$shippingCity=dist_mobile_str($input,'shipping_city',$billCity);
$shippingState=dist_mobile_str($input,'shipping_state',$billState);
$shippingPincode=dist_mobile_str($input,'shipping_pincode',$billPincode);
$shippingContact=dist_mobile_str($input,'shipping_contact',$billContact);

$items=$input['items']??null;
if(!is_array($items)||!$items){
    $ids=$input['product_id']??[];$qtys=$input['product_quantity']??[];$prices=$input['product_price']??[];
    if(is_array($ids)){$items=[];foreach($ids as $i=>$pid)$items[]=['product_id'=>$pid,'quantity'=>$qtys[$i]??0,'price'=>$prices[$i]??null];}
}
if(!is_array($items)||!$items)fail('At least one product item is required.',422);
$products=[];$subtotal=0.0;
foreach($items as $item){
    if(!is_array($item))continue;
    $pid=max(0,(int)($item['product_id']??$item['id']??0));$qty=max(0,(int)($item['quantity']??$item['product_quantity']??0));
    if($pid<1||$qty<1)continue;
    $ps=$db->prepare('SELECT id,name,COALESCE(NULLIF(billing_case,0.00),NULLIF(mrp_case,0.00),price) AS price FROM products WHERE id=? LIMIT 1');
    $ps->bind_param('i',$pid);$ps->execute();$product=$ps->get_result()->fetch_assoc();$ps->close();
    if(!$product)fail('A selected product was not found.',422,['product_id'=>$pid]);
    $price=array_key_exists('price',$item)&&$item['price']!==null?(float)$item['price']:(float)$product['price'];
    if($price<0||!is_finite($price))fail('Invalid product price.',422,['product_id'=>$pid]);
    $line=round($price*$qty,2);$subtotal+=$line;
    $products[]=['product_id'=>$pid,'product_name'=>(string)$product['name'],'product_price'=>$price,'product_quantity'=>$qty,'product_totalprice'=>$line];
}
if(!$products)fail('Add at least one valid product with quantity greater than zero.',422);
$subtotal=round($subtotal,2);
$baseNo=dist_mobile_str($input,'invoice_number','INV-N-'.date('ymd').'-'.random_int(1000,9999));

$db->begin_transaction();
try{
    $invoiceNo=dist_invoice_unique_number($db,$baseNo);
    $dueDateValue=$dueDate!==''?$dueDate:null;
    $paymentDateValue=$paymentDate!==''?$paymentDate:null;
    $orderTypes='ii'.str_repeat('s',11).'d'.str_repeat('s',6);
    $orderSql="INSERT INTO retailer_orders(
        user_id,salesman_id,invoice_number,invoice_date,invoice_status,payment_status,payment_method,
        bill_address,bill_city,bill_state,bill_pincode,bill_contactnumber,due_date,payment_date,total,
        shipping_name,shipping_address,shipping_city,shipping_state,shipping_pincode,shipping_contact,
        payment_done_by,dispatch_status,packing_status,order_status
    ) VALUES(?,?,?,?, 'Pending',?,?,?,?,?,?,?,?,?,?, ?,?,?,?,?,?,'retailer','Pending','Pending','Pending')";
    $os=$db->prepare($orderSql);
    $os->bind_param($orderTypes,$retailerUserId,$salesmanId,$invoiceNo,$invoiceDate,$paymentStatusOrder,$paymentMethod,$billAddress,$billCity,$billState,$billPincode,$billContact,$dueDateValue,$paymentDateValue,$subtotal,$shippingName,$shippingAddress,$shippingCity,$shippingState,$shippingPincode,$shippingContact);
    $os->execute();$orderId=(int)$db->insert_id;$os->close();

    $invoiceDateTime=$invoiceDate.' '.date('H:i:s');
    $is=$db->prepare("INSERT INTO invoices(order_id,invoice_number,invoice_date,user_type,payment_status,payment_method,subtotal,retailer_id,salesman_id,payment_done_by,due_date) VALUES(?,?,?,'retailer',?,?,?,?,?,'retailer',?)");
    $is->bind_param('issssdiis',$orderId,$invoiceNo,$invoiceDateTime,$invoicePaymentStatus,$paymentMethod,$subtotal,$retailerUserId,$salesmanId,$dueDateValue);
    $is->execute();$invoiceId=(int)$db->insert_id;$is->close();

    $ds=$db->prepare('INSERT INTO retailer_order_details(order_id,product_id,product_name,product_price,product_quantity,product_totalprice) VALUES(?,?,?,?,?,?)');
    foreach($products as $item){$ds->bind_param('iisdid',$orderId,$item['product_id'],$item['product_name'],$item['product_price'],$item['product_quantity'],$item['product_totalprice']);$ds->execute();}
    $ds->close();
    $db->commit();
    ok([
        'order_id'=>$orderId,'invoice_id'=>$invoiceId,'invoice_number'=>$invoiceNo,'invoice_date'=>$invoiceDateTime,
        'retailer_id'=>$retailerUserId,'retailer_name'=>(string)($retailer['name']??''),'subtotal'=>$subtotal,
        'payment_status'=>$invoicePaymentStatus,'payment_method'=>$paymentMethod,'items'=>$products,
        'invoice_pdf_url'=>null
    ],'Invoice created successfully.',201);
}catch(Throwable $e){
    $db->rollback();error_log('[ozie-api distributor create_invoice] '.$e->getMessage());
    fail('Unable to create invoice. Please check required database columns and server logs.',500);
}
