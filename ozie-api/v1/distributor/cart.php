<?php
if (!defined('OZIE_API')) fail('Direct access is not permitted.', 403);
require_once __DIR__ . '/../../core/distributor_order_helpers.php';
[$db, $user, $userId, $dist] = ozie_dist_order_context();
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

if ($method === 'GET') {
    ok(ozie_dist_order_get_cart($db, $userId), 'Distributor cart loaded successfully.');
}
if ($method !== 'POST') fail('Method not allowed.', 405);

$body = json_body();
$action = strtolower(trim((string)($body['action'] ?? 'add')));
$sessionId = 'api-distributor-' . $userId;

try {
    $db->begin_transaction();
    if ($action === 'clear') {
        $stmt = $db->prepare('DELETE FROM distributor_cart WHERE user_id = ?');
        $stmt->bind_param('i', $userId);
        $stmt->execute();
        $deleted = $stmt->affected_rows;
        $stmt->close();
        $db->commit();
        ok(['removed_items' => max(0, $deleted), 'cart' => ozie_dist_order_get_cart($db, $userId)], 'Distributor cart cleared.');
    }

    if ($action === 'remove') {
        $cartId = (int)($body['cart_item_id'] ?? 0);
        $productId = (int)($body['product_id'] ?? 0);
        if ($cartId > 0) {
            $stmt = $db->prepare('DELETE FROM distributor_cart WHERE id = ? AND user_id = ?');
            $stmt->bind_param('ii', $cartId, $userId);
        } elseif ($productId > 0) {
            $stmt = $db->prepare('DELETE FROM distributor_cart WHERE product_id = ? AND user_id = ?');
            $stmt->bind_param('ii', $productId, $userId);
        } else {
            throw new DomainException('cart_item_id or product_id is required.', 422);
        }
        $stmt->execute();
        $deleted = $stmt->affected_rows;
        $stmt->close();
        $db->commit();
        ok(['removed_rows' => max(0, $deleted), 'cart' => ozie_dist_order_get_cart($db, $userId)], 'Cart item removed.');
    }

    if (!in_array($action, ['add', 'update', 'set'], true)) {
        throw new DomainException('Unsupported cart action. Use add, update, remove or clear.', 422);
    }
    $productId = (int)($body['product_id'] ?? 0);
    $quantity = (int)($body['quantity'] ?? 1);
    if ($productId <= 0) throw new DomainException('A valid product_id is required.', 422);
    if ($quantity <= 0 || $quantity > 100000) throw new DomainException('Quantity must be between 1 and 100000 cases.', 422);

    $pStmt = $db->prepare('SELECT id, name, price, billing_case, stock, availability_status FROM manufacturer_inventory WHERE id = ? FOR UPDATE');
    $pStmt->bind_param('i', $productId);
    $pStmt->execute();
    $product = $pStmt->get_result()->fetch_assoc();
    $pStmt->close();
    if (!$product) throw new DomainException('Product was not found in manufacturer inventory.', 404);
    if (strtolower((string)($product['availability_status'] ?? 'available')) !== 'available' || (int)$product['stock'] <= 0) {
        throw new DomainException('This product is currently unavailable or out of stock.', 409);
    }

    $find = $db->prepare('SELECT id, product_quantity FROM distributor_cart WHERE user_id = ? AND product_id = ? ORDER BY id ASC FOR UPDATE');
    $find->bind_param('ii', $userId, $productId);
    $find->execute();
    $existingRows = $find->get_result()->fetch_all(MYSQLI_ASSOC);
    $find->close();
    $existingQty = 0;
    foreach ($existingRows as $row) $existingQty += (int)$row['product_quantity'];
    $newQty = $action === 'add' ? ($existingQty + $quantity) : $quantity;
    if ($newQty > (int)$product['stock']) {
        throw new DomainException('Only ' . max(0, (int)$product['stock'] - ($action === 'add' ? $existingQty : 0)) . ' case(s) are available for this product.', 409);
    }
    $billing = (float)($product['billing_case'] ?? 0);
    if ($billing <= 0) $billing = (float)($product['price'] ?? 0);
    if ($billing <= 0) throw new DomainException('Product price is not configured. Please contact the manufacturer.', 409);
    $name = (string)$product['name'];

    if ($existingRows) {
        $firstId = (int)$existingRows[0]['id'];
        $u = $db->prepare('UPDATE distributor_cart SET product_quantity = ?, product_name = ?, price = ?, billing_case = ?, session_id = ? WHERE id = ? AND user_id = ?');
        $u->bind_param('isddsii', $newQty, $name, $billing, $billing, $sessionId, $firstId, $userId);
        $u->execute();
        $u->close();
        if (count($existingRows) > 1) {
            $duplicateIds = array_map(static function ($r) { return (int)$r['id']; }, array_slice($existingRows, 1));
            $placeholders = implode(',', array_fill(0, count($duplicateIds), '?'));
            $types = str_repeat('i', count($duplicateIds) + 1);
            $params = array_merge($duplicateIds, [$userId]);
            $del = $db->prepare("DELETE FROM distributor_cart WHERE id IN ($placeholders) AND user_id = ?");
            ozie_dist_order_bind($del, $types, $params);
            $del->execute();
            $del->close();
        }
    } else {
        $i = $db->prepare('INSERT INTO distributor_cart (session_id, user_id, product_id, product_name, price, billing_case, product_quantity) VALUES (?, ?, ?, ?, ?, ?, ?)');
        $i->bind_param('siisddi', $sessionId, $userId, $productId, $name, $billing, $billing, $newQty);
        $i->execute();
        $i->close();
    }
    $db->commit();
    ok(['cart' => ozie_dist_order_get_cart($db, $userId)], $action === 'add' ? 'Product added to distributor cart.' : 'Cart quantity updated.');
} catch (DomainException $e) {
    if ($db->errno === 0) { /* transaction may already have been rolled back by server */ }
    try { $db->rollback(); } catch (Throwable $ignored) {}
    fail($e->getMessage(), $e->getCode() >= 400 && $e->getCode() <= 499 ? $e->getCode() : 422);
} catch (Throwable $e) {
    try { $db->rollback(); } catch (Throwable $ignored) {}
    error_log('[ozie-api distributor cart] ' . get_class($e) . ': ' . $e->getMessage());
    fail('Unable to update distributor cart. Please try again.', 500);
}
