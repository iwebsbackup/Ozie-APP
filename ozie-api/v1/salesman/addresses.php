<?php
/**
 * Ozie API — Salesman ke assigned retailers ki addresses fetch karo
 * ----------------------------------------------------------------
 * Endpoint : GET v1/salesman/addresses
 * Auth     : Bearer token (salesman, TL, distributor, admin)
 *
 * Query Params (optional):
 *   ?salesman_id=5          — sirf admin/dist/TL use kar sakte hain, 
 *                             salesman ke liye ignore hoga (apna ID auto-set)
 *   ?retailer_id=42         — ek specific retailer ki address fetch karo
 *   ?city=Delhi             — city filter
 *   ?state=Delhi            — state filter
 *   ?page=1                 — pagination (default: 1)
 *   ?limit=20               — per page records (default: 20, max: 100)
 *
 * Response:
 * {
 *   "success": true,
 *   "message": "Addresses fetched successfully.",
 *   "data": {
 *     "salesman_id"   : 5,
 *     "salesman_name" : "Ravi Kumar",
 *     "total"         : 3,
 *     "page"          : 1,
 *     "limit"         : 20,
 *     "addresses"     : [ { ... }, ... ]
 *   }
 * }
 */

if (!defined('OZIE_API')) { http_response_code(403); exit('Direct access not permitted.'); }

/* ------------------------------------------------------------------ */
/*  Auth + role check                                                   */
/* ------------------------------------------------------------------ */
$user = require_auth();
$db   = db();
$uid  = (int)$user['id'];

$userType = strtolower((string)($user['user_type'] ?? ''));

$allowedRoles = ['salesman', 'sales_team_leader', 'distributor', 'admin'];
if (!in_array($userType, $allowedRoles, true)) {
    fail('Access denied. Only salesman, team leader, distributor or admin allowed.', 403);
}

/* ------------------------------------------------------------------ */
/*  Salesman ID resolve karo                                            */
/* ------------------------------------------------------------------ */
$salesman_id = 0;

if ($userType === 'salesman') {
    // Apna ID auto-fetch
    $sm = $db->prepare("SELECT id, name FROM salesman WHERE user_id = ? LIMIT 1");
    $sm->bind_param('i', $uid);
    $sm->execute();
    $smRow = $sm->get_result()->fetch_assoc();
    $sm->close();

    if (!$smRow) {
        fail('Salesman profile not found for this account.', 404);
    }
    $salesman_id   = (int)$smRow['id'];
    $salesman_name = $smRow['name'];

} else {
    // Admin / TL / Distributor — query param se salesman_id lo
    $salesman_id = isset($_GET['salesman_id']) ? (int)$_GET['salesman_id'] : 0;

    if ($salesman_id <= 0) {
        fail('salesman_id query parameter is required for your role.', 422);
    }

    // Validate salesman exists
    $sv = $db->prepare("SELECT id, name FROM salesman WHERE id = ? LIMIT 1");
    $sv->bind_param('i', $salesman_id);
    $sv->execute();
    $svRow = $sv->get_result()->fetch_assoc();
    $sv->close();

    if (!$svRow) {
        fail('No salesman found with the given salesman_id.', 404);
    }
    $salesman_name = $svRow['name'];
}

/* ------------------------------------------------------------------ */
/*  Query Params                                                        */
/* ------------------------------------------------------------------ */
$retailer_id = isset($_GET['retailer_id']) ? (int)$_GET['retailer_id'] : 0;
$city_filter  = trim($_GET['city']  ?? '');
$state_filter = trim($_GET['state'] ?? '');
$page         = max(1, (int)($_GET['page']  ?? 1));
$limit        = min(100, max(1, (int)($_GET['limit'] ?? 20)));
$offset       = ($page - 1) * $limit;

/* ------------------------------------------------------------------ */
/*  Query Build                                                         */
/* ------------------------------------------------------------------ */
$where   = ["v.salesman_id = ?"];
$params  = [$salesman_id];
$types   = 'i';

if ($retailer_id > 0) {
    $where[]  = "v.id = ?";
    $params[] = $retailer_id;
    $types   .= 'i';
}

if ($city_filter !== '') {
    $where[]  = "v.city LIKE ?";
    $params[] = "%$city_filter%";
    $types   .= 's';
}

if ($state_filter !== '') {
    $where[]  = "v.state LIKE ?";
    $params[] = "%$state_filter%";
    $types   .= 's';
}

$whereSQL = implode(' AND ', $where);

/* ------------------------------------------------------------------ */
/*  Total Count                                                         */
/* ------------------------------------------------------------------ */
$cntStmt = $db->prepare("SELECT COUNT(*) AS total FROM vendor_data_sheet v WHERE $whereSQL");
$cntStmt->bind_param($types, ...$params);
$cntStmt->execute();
$total = (int)($cntStmt->get_result()->fetch_assoc()['total'] ?? 0);
$cntStmt->close();

/* ------------------------------------------------------------------ */
/*  Fetch Addresses                                                     */
/* ------------------------------------------------------------------ */
$fetchSQL = "
    SELECT
        v.id                AS retailer_id,
        v.shop_name,
        v.license_vendor_name,
        v.contact_number,
        v.building_number,
        v.street_name,
        v.landmark,
        v.area_locality,
        v.city,
        v.state,
        v.pincode,
        v.country,
        v.full_address,
        v.exact_location,
        v.gps_coordinates,
        v.area_territory,
        v.latitude,
        v.longitude,
        v.outlet_type,
        v.final_status,
        v.tl_review_status,
        v.salesman_id
    FROM vendor_data_sheet v
    WHERE $whereSQL
    ORDER BY v.id DESC
    LIMIT ? OFFSET ?
";

$params[] = $limit;
$params[] = $offset;
$types   .= 'ii';

$stmt = $db->prepare($fetchSQL);
$stmt->bind_param($types, ...$params);
$stmt->execute();
$rows = $stmt->get_result()->fetch_all(MYSQLI_ASSOC);
$stmt->close();

/* ------------------------------------------------------------------ */
/*  Format rows                                                         */
/* ------------------------------------------------------------------ */
$addresses = [];
foreach ($rows as $r) {
    $addresses[] = [
        'retailer_id'         => (int)$r['retailer_id'],
        'shop_name'           => $r['shop_name']           ?? '',
        'license_vendor_name' => $r['license_vendor_name'] ?? '',
        'contact_number'      => $r['contact_number']      ?? '',
        'address'             => [
            'building_number' => $r['building_number'] ?? '',
            'street_name'     => $r['street_name']     ?? '',
            'landmark'        => $r['landmark']        ?? '',
            'area_locality'   => $r['area_locality']   ?? '',
            'city'            => $r['city']            ?? '',
            'state'           => $r['state']           ?? '',
            'pincode'         => $r['pincode']         ?? '',
            'country'         => $r['country']         ?? 'India',
            'full_address'    => $r['full_address']    ?? $r['exact_location'] ?? '',
            'area_territory'  => $r['area_territory']  ?? '',
            'gps_coordinates' => $r['gps_coordinates'] ?? '',
            'latitude'        => (float)($r['latitude']  ?? 0),
            'longitude'       => (float)($r['longitude'] ?? 0),
        ],
        'outlet_type'         => $r['outlet_type']    ?? '',
        'final_status'        => $r['final_status']   ?? '',
        'tl_review_status'    => $r['tl_review_status'] ?? '',
    ];
}

/* ------------------------------------------------------------------ */
/*  Response                                                            */
/* ------------------------------------------------------------------ */
ok([
    'salesman_id'   => $salesman_id,
    'salesman_name' => $salesman_name,
    'total'         => $total,
    'page'          => $page,
    'limit'         => $limit,
    'addresses'     => $addresses,
], 'Addresses fetched successfully.');

