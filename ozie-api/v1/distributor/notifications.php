<?php
require_once __DIR__ . '/../../core/distributor_mobile_helpers.php';
$ctx=dist_mobile_context();$db=$ctx['db'];$userId=(int)$ctx['user_id'];
$method=$_SERVER['REQUEST_METHOD']??'GET';

if($method==='GET'){
    $page=max(1,(int)($_GET['page']??1));$limit=min(100,max(1,(int)($_GET['limit']??20)));$offset=($page-1)*$limit;
    $unreadOnly=filter_var($_GET['unread_only']??false,FILTER_VALIDATE_BOOLEAN);
    $type=trim((string)($_GET['type']??''));
    $where=["(n.user_id=? OR (n.user_id=0 AND n.type IN ('distributor','general')))" ];$types='i';$params=[$userId];
    if($unreadOnly){$where[]='n.is_read=0';}
    if($type!==''){$where[]='n.type=?';$types.='s';$params[]=$type;}
    $w=implode(' AND ',$where);
    $c=$db->prepare("SELECT COUNT(*) AS total FROM notifications n WHERE {$w}");$p=$params;dist_mobile_bind($c,$types,$p);$c->execute();$total=(int)($c->get_result()->fetch_assoc()['total']??0);$c->close();
    $st=$db->prepare("SELECT n.id,n.user_id,n.type,n.message,n.related_id,n.is_read,n.created_at FROM notifications n WHERE {$w} ORDER BY n.created_at DESC,n.id DESC LIMIT ? OFFSET ?");
    $p=$params;$t=$types.'ii';$p[]=$limit;$p[]=$offset;dist_mobile_bind($st,$t,$p);$st->execute();$rs=$st->get_result();$items=[];
    while($n=$rs->fetch_assoc()){$n['id']=(int)$n['id'];$n['user_id']=(int)$n['user_id'];$n['related_id']=$n['related_id']!==null?(int)$n['related_id']:null;$n['is_read']=(bool)$n['is_read'];$n['is_mutable']=($n['user_id']===$userId);$items[]=$n;}$st->close();
    $un=$db->prepare("SELECT SUM(is_read=0) AS unread_count FROM notifications WHERE user_id=?");$un->bind_param('i',$userId);$un->execute();$unread=(int)($un->get_result()->fetch_assoc()['unread_count']??0);$un->close();
    $broadcast=$db->query("SELECT COUNT(*) AS c FROM notifications WHERE user_id=0 AND type IN ('distributor','general') AND is_read=0")->fetch_assoc();
    ok(['summary'=>['unread_count'=>$unread,'unread_broadcast_count'=>(int)($broadcast['c']??0),'total'=>$total], 'notifications'=>$items,'pagination'=>['page'=>$page,'limit'=>$limit,'total'=>$total,'total_pages'=>(int)ceil($total/max(1,$limit))]],'Distributor notifications loaded successfully.');
}

if($method==='POST'){
    $input=dist_mobile_input();$action=strtolower(dist_mobile_str($input,'action'));
    $ids=$input['notification_ids']??$input['ids']??[];
    if(isset($input['notification_id']))$ids[]=(int)$input['notification_id'];
    if(!is_array($ids))$ids=[$ids];
    $ids=array_values(array_unique(array_filter(array_map('intval',$ids),fn($v)=>$v>0)));
    if(in_array($action,['mark_read','read'],true)){
        if(!$ids)fail('notification_id or notification_ids is required.',422);
        $ph=implode(',',array_fill(0,count($ids),'?'));$types=str_repeat('i',count($ids)+1);$params=array_merge([$userId],$ids);
        $st=$db->prepare("UPDATE notifications SET is_read=1 WHERE user_id=? AND id IN ({$ph})");dist_mobile_bind($st,$types,$params);$st->execute();$changed=$st->affected_rows;$st->close();
        ok(['updated'=>$changed],'Notification(s) marked as read.');
    }
    if(in_array($action,['mark_all_read','read_all'],true)){
        $st=$db->prepare("UPDATE notifications SET is_read=1 WHERE user_id=? AND is_read=0");$st->bind_param('i',$userId);$st->execute();$changed=$st->affected_rows;$st->close();ok(['updated'=>$changed],'All your notifications marked as read.');
    }
    if(in_array($action,['delete','delete_selected'],true)){
        if(!$ids)fail('notification_id or notification_ids is required.',422);
        $ph=implode(',',array_fill(0,count($ids),'?'));$types=str_repeat('i',count($ids)+1);$params=array_merge([$userId],$ids);
        $st=$db->prepare("DELETE FROM notifications WHERE user_id=? AND id IN ({$ph})");dist_mobile_bind($st,$types,$params);$st->execute();$changed=$st->affected_rows;$st->close();ok(['deleted'=>$changed],'Notification(s) deleted.');
    }
    if($action==='delete_all' || $action==='delete_read'){
        $sql="DELETE FROM notifications WHERE user_id=?".($action==='delete_read'?' AND is_read=1':'');$st=$db->prepare($sql);$st->bind_param('i',$userId);$st->execute();$changed=$st->affected_rows;$st->close();ok(['deleted'=>$changed],'Your notifications deleted.');
    }
    fail('Unsupported notification action. Shared broadcast notifications are read-only.',422);
}
fail('Method not allowed.',405);
