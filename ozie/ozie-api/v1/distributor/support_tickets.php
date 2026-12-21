<?php
require_once __DIR__ . '/../../core/distributor_mobile_helpers.php';
$ctx = dist_mobile_context();
$db = $ctx['db'];
$userId = (int)$ctx['user_id'];
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

// Match raise-support-ticket.php: add optional response/feedback fields when absent.
try {
    if (!dist_mobile_column_exists($db, 'support_tickets', 'satisfaction_rating')) {
        $db->query("ALTER TABLE support_tickets ADD COLUMN satisfaction_rating VARCHAR(20) DEFAULT NULL");
    }
    if (!dist_mobile_column_exists($db, 'support_tickets', 'solution_attachment')) {
        $db->query("ALTER TABLE support_tickets ADD COLUMN solution_attachment VARCHAR(255) DEFAULT NULL");
    }
} catch (Throwable $e) {
    error_log('[ozie-api distributor support schema] '.$e->getMessage());
}
$hasSolutionAttachment = dist_mobile_column_exists($db, 'support_tickets', 'solution_attachment');
$hasRating = dist_mobile_column_exists($db, 'support_tickets', 'satisfaction_rating');

if ($method === 'GET') {
    // manage-support-tickets.php shows the distributor's support inbox (all tickets).
    // view=mine mirrors the personal ticket list on raise-support-ticket.php.
    $ticketId = max(0, (int)($_GET['ticket_id'] ?? $_GET['id'] ?? 0));
    $ticketNo = trim((string)($_GET['ticket_number'] ?? ''));
    $status = strtolower(trim((string)($_GET['status'] ?? '')));
    $search = trim((string)($_GET['search'] ?? ''));
    $view = strtolower(trim((string)($_GET['view'] ?? 'all')));
    $page = max(1, (int)($_GET['page'] ?? 1));
    $limit = min(100, max(1, (int)($_GET['limit'] ?? 15)));
    $offset = ($page - 1) * $limit;

    $where = [];
    $types = '';
    $params = [];
    if ($view === 'mine') { $where[] = 'user_id=? AND user_type=\'distributor\''; $types .= 'i'; $params[] = $userId; }
    if ($ticketId > 0) { $where[] = 'id=?'; $types .= 'i'; $params[] = $ticketId; }
    elseif ($ticketNo !== '') { $where[] = 'ticket_number=?'; $types .= 's'; $params[] = $ticketNo; }
    if (in_array($status, ['open','pending','solved'], true)) { $where[] = 'LOWER(status)=?'; $types .= 's'; $params[] = $status; }
    if ($search !== '') {
        $where[] = '(ticket_number LIKE ? OR subject LIKE ? OR description LIKE ? OR ticket_type LIKE ?)';
        $like = '%' . $search . '%'; $types .= 'ssss'; array_push($params, $like, $like, $like, $like);
    }
    $whereSql = $where ? implode(' AND ', $where) : '1=1';

    if ($ticketId > 0 || $ticketNo !== '') {
        $st = $db->prepare("SELECT * FROM support_tickets WHERE {$whereSql} LIMIT 1");
        $p = $params; dist_mobile_bind($st, $types, $p); $st->execute(); $ticket = $st->get_result()->fetch_assoc(); $st->close();
        if (!$ticket) fail('Support ticket not found.', 404);
        $ticket['id'] = (int)$ticket['id'];
        $ticket['attachment_url'] = !empty($ticket['attachment']) ? dist_mobile_public_url('uploads/' . $ticket['attachment']) : null;
        $ticket['solution_attachment_url'] = !empty($ticket['solution_attachment']) ? dist_mobile_public_url('uploads/' . $ticket['solution_attachment']) : null;
        ok(['ticket'=>$ticket, 'permissions'=>['can_view'=>true,'can_update_status'=>true]], 'Support ticket details loaded successfully.');
    }

    $count = $db->prepare("SELECT COUNT(*) AS total FROM support_tickets WHERE {$whereSql}");
    $p = $params; dist_mobile_bind($count, $types, $p); $count->execute(); $total = (int)($count->get_result()->fetch_assoc()['total'] ?? 0); $count->close();
    $st = $db->prepare("SELECT * FROM support_tickets WHERE {$whereSql} ORDER BY created_at DESC,id DESC LIMIT ? OFFSET ?");
    $p = $params; $t = $types . 'ii'; $p[] = $limit; $p[] = $offset; dist_mobile_bind($st, $t, $p); $st->execute();
    $rs = $st->get_result(); $tickets = [];
    while ($ticket = $rs->fetch_assoc()) {
        $ticket['id'] = (int)$ticket['id'];
        $ticket['attachment_url'] = !empty($ticket['attachment']) ? dist_mobile_public_url('uploads/' . $ticket['attachment']) : null;
        $ticket['solution_attachment_url'] = !empty($ticket['solution_attachment']) ? dist_mobile_public_url('uploads/' . $ticket['solution_attachment']) : null;
        $tickets[] = $ticket;
    }
    $st->close();

    $summary = ['open_count'=>0,'pending_count'=>0,'solved_count'=>0,'total'=>0];
    $sum = $db->query("SELECT COUNT(*) AS total,SUM(LOWER(status)='open') AS open_count,SUM(LOWER(status)='pending') AS pending_count,SUM(LOWER(status)='solved') AS solved_count FROM support_tickets");
    if ($sum) { $summary = array_merge($summary, $sum->fetch_assoc() ?: []); $sum->close(); }
    foreach (['total','open_count','pending_count','solved_count'] as $k) $summary[$k] = (int)($summary[$k] ?? 0);
    ok([
        'summary'=>$summary,
        'tickets'=>$tickets,
        'permissions'=>['can_view'=>true,'can_create'=>true,'can_update_status'=>true,'can_rate_own_ticket'=>true],
        'pagination'=>['page'=>$page,'limit'=>$limit,'total'=>$total,'total_pages'=>(int)ceil($total/max(1,$limit))]
    ], 'Support tickets loaded successfully.');
}

if ($method === 'POST') {
    $input = dist_mobile_input();
    $action = strtolower(dist_mobile_str($input, 'action', 'submit_ticket'));

    if ($action === 'update_status') {
        $ticketId = max(0, (int)($input['ticket_id'] ?? $input['id'] ?? 0));
        $statusRaw = trim(dist_mobile_str($input, 'status'));
        $statusMap = ['open'=>'Open','pending'=>'Pending','solved'=>'Solved'];
        $status = $statusMap[strtolower($statusRaw)] ?? '';
        if ($ticketId < 1 || $status === '') fail('ticket_id and status (Open, Pending, Solved) are required.', 422);
        $solution = dist_mobile_str($input, 'solution_comment');
        $solutionFile = null;
        if ($hasSolutionAttachment) {
            $solutionFile = dist_mobile_upload('solution_attachment', 'support-solution', ['application/pdf'=>'pdf','image/jpeg'=>'jpg','image/png'=>'png','image/webp'=>'webp'], 5242880);
        }
        if ($status === 'Solved') {
            if ($hasSolutionAttachment && $solutionFile) {
                $st = $db->prepare("UPDATE support_tickets SET status='Solved',solution_comment=?,solution_attachment=?,solved_by='distributor',solved_at=NOW(),updated_at=NOW() WHERE id=?");
                $st->bind_param('ssi', $solution, $solutionFile, $ticketId);
            } else {
                $st = $db->prepare("UPDATE support_tickets SET status='Solved',solution_comment=?,solved_by='distributor',solved_at=NOW(),updated_at=NOW() WHERE id=?");
                $st->bind_param('si', $solution, $ticketId);
            }
        } else {
            $st = $db->prepare('UPDATE support_tickets SET status=?,updated_at=NOW() WHERE id=?');
            $st->bind_param('si', $status, $ticketId);
        }
        $st->execute(); $changed = $st->affected_rows; $st->close();
        if ($changed < 0) fail('Unable to update ticket status.', 500);
        ok(['ticket_id'=>$ticketId,'status'=>$status,'solution_attachment_url'=>$solutionFile ? dist_mobile_public_url('uploads/'.$solutionFile) : null], 'Ticket updated successfully.');
    }

    if ($action === 'rate_ticket') {
        $ticketId = max(0, (int)($input['ticket_id'] ?? 0));
        $rating = strtolower(dist_mobile_str($input, 'rating', dist_mobile_str($input, 'satisfaction_rating')));
        if ($ticketId < 1 || !in_array($rating, ['satisfied','unsatisfied'], true)) fail('Valid ticket_id and rating (satisfied/unsatisfied) are required.', 422);
        if (!$hasRating) fail('satisfaction_rating column is missing. Apply the support ticket migration from README.md.', 409);
        $st = $db->prepare("UPDATE support_tickets SET satisfaction_rating=?,updated_at=NOW() WHERE id=? AND user_id=? AND user_type='distributor'");
        $st->bind_param('sii', $rating, $ticketId, $userId); $st->execute(); $changed = $st->affected_rows; $st->close();
        if ($changed < 1) fail('Ticket not found, or rating is unchanged.', 404);
        ok(['ticket_id'=>$ticketId,'satisfaction_rating'=>$rating], 'Ticket feedback submitted successfully.');
    }

    if (!in_array($action, ['submit_ticket','create_ticket'], true)) fail('Unsupported support action.', 422);
    $ticketType = dist_mobile_str($input, 'ticket_type');
    $subject = dist_mobile_str($input, 'subject');
    $description = dist_mobile_str($input, 'description');
    $orderId = dist_mobile_str($input, 'order_id');
    if ($ticketType === '' || $subject === '' || $description === '') fail('ticket_type, subject and description are required.', 422);
    if (mb_strlen($subject) > 255 || mb_strlen($description) > 10000) fail('Subject or description exceeds the permitted length.', 422);
    $attachment = dist_mobile_upload('attachment', 'support-distributor', ['application/pdf'=>'pdf','image/jpeg'=>'jpg','image/png'=>'png','image/webp'=>'webp'], 5242880);
    $ticketNo = 'TK-' . random_int(100000,999999);
    for ($i=0; $i<8; $i++) {
        $chk = $db->prepare('SELECT id FROM support_tickets WHERE ticket_number=? LIMIT 1');
        $chk->bind_param('s', $ticketNo); $chk->execute(); $taken = $chk->get_result()->fetch_assoc(); $chk->close();
        if (!$taken) break;
        $ticketNo = 'TK-' . random_int(100000,999999);
    }

    $db->begin_transaction();
    try {
        $st = $db->prepare("INSERT INTO support_tickets(ticket_number,user_id,user_type,ticket_type,subject,description,order_id,attachment,status,created_at,updated_at) VALUES(?,?,'distributor',?,?,?,?,?,'Open',NOW(),NOW())");
        $st->bind_param('sisssss', $ticketNo, $userId, $ticketType, $subject, $description, $orderId, $attachment);
        $st->execute(); $ticketId = (int)$db->insert_id; $st->close();
        $message = "New support ticket raised: {$ticketNo} ({$ticketType})";
        $n = $db->prepare("INSERT INTO notifications(user_id,type,message,related_id,is_read,created_at) VALUES(?,'distributor',?,?,0,NOW())");
        $n->bind_param('isi', $userId, $message, $ticketId); $n->execute(); $n->close();
        if (dist_mobile_table_exists($db, 'admin_notifications')) {
            $title = "Support Ticket Raised: {$ticketNo} ({$ticketType})";
            $adminMessage = "Ticket #{$ticketNo} raised by Distributor (User #{$userId}): {$subject}";
            $a = $db->prepare('INSERT INTO admin_notifications(title,message,is_read,created_at,user_id) VALUES(?,?,0,NOW(),?)');
            $a->bind_param('ssi', $title, $adminMessage, $userId); $a->execute(); $a->close();
        }
        // Website notifies manufacturer users for non-technical distributor tickets.
        if (strtolower($ticketType) !== 'technical issue') {
            $broadcastMessage = "Distributor raised support ticket {$ticketNo}: {$subject}";
            $b = $db->prepare("INSERT INTO notifications(user_id,type,message,related_id,is_read,created_at) VALUES(0,'manufacturer',?,?,0,NOW())");
            $b->bind_param('si', $broadcastMessage, $ticketId); $b->execute(); $b->close();
        }
        $db->commit();
        ok(['ticket_id'=>$ticketId,'ticket_number'=>$ticketNo,'status'=>'Open','attachment_url'=>$attachment ? dist_mobile_public_url('uploads/'.$attachment) : null], 'Support ticket created successfully.', 201);
    } catch (Throwable $e) {
        $db->rollback(); if ($attachment) @unlink(dirname(__DIR__,3).'/uploads/'.$attachment);
        error_log('[ozie-api distributor support] '.$e->getMessage()); fail('Unable to create support ticket. Please check server logs.', 500);
    }
}

fail('Method not allowed.', 405);
