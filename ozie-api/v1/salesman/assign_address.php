<?php
/**
 * Ozie API — Salesman ko Retailer/Vendor ka Address Assign karna
 * ---------------------------------------------------------------
 * Endpoint : POST v1/salesman/assign-address
 * Auth     : Bearer token (salesman ya admin/distributor/TL)
 *
 * ── Salesman khud apne assigned retailer ka address update kare ──
 * Body (JSON):
 * {
 *   "retailer_id"      : 42,          // vendor_data_sheet.id  (required)
 *   "building_number"  : "12-B",      // required
 *   "street_name"      : "MG Road",   // required
 *   "landmark"         : "Near SBI",  // optional
 *   "area_locality"    : "Lajpat Nagar", // required
 *   "city"             : "Delhi",     // required
 *   "state"            : "Delhi",     // required
 *   "pincode"          : "110024",    // required, 6 digits
 *   "country"          : "India",     // optional, default = India
 *   "latitude"         : 28.5700,     // optional
 *   "longitude"        : 77.2300,     // optional
 *   "gps_coordinates"  : "28.5700,77.2300",  // optional
 *   "area_territory"   : "South Delhi"        // optional
 * }
 *
 * ── Admin / Distributor / TL ke liye salesman assign bhi ho sakta hai ──
 *   "assigned_salesman_id" : 7        // optional, sirf admin/dist/TL use kar sakte hain
 *
 * Response (success):
 * {
 *   "success": true,
 *   "message": "Address assigned successfully.",
 *   "data": {
 *     "retailer_id"   : 42,
 *     "full_address"  : "12-B, MG Road, Near SBI, Lajpat Nagar, Delhi, Delhi - 110024, India",
 *     "latitude"      : 28.57,
 *     "longitude"     : 77.23,
 *     "salesman_id"   : 5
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

// Allowed roles
$allowedRoles = ['salesman', 'sales_team_leader', 'distributor', 'admin'];
if (!in_array($userType, $allowedRoles, true)) {
    fail('Access denied. Only salesman, team leader, distributor or admin can assign addresses.', 403);
}

/* ------------------------------------------------------------------ */
/*  Input                                                               */
/* ------------------------------------------------------------------ */
$body = json_body();

$retailer_id = isset($body['retailer_id']) ? (int)$body['retailer_id'] : 0;
if ($retailer_id <= 0) {
    fail('retailer_id is required.', 422);
}

// Address fields
$building_number = trim($body['building_number'] ?? '');
$street_name     = trim($body['street_name']     ?? '');
$landmark        = trim($body['landmark']        ?? '');
$area_locality   = trim($body['area_locality']   ?? '');
$city            = trim($body['city']            ?? '');
$state           = trim($body['state']           ?? '');
$pincode         = trim($body['pincode']         ?? '');
$country         = trim($body['country']         ?? 'India');
$latitude        = isset($body['latitude'])  ? (float)$body['latitude']  : 0.0;
$longitude       = isset($body['longitude']) ? (float)$body['longitude'] : 0.0;
$gps_coordinates = trim($body['gps_coordinates'] ?? '');
$area_territory  = trim($body['area_territory']  ?? '');

/* ------------------------------------------------------------------ */
/*  Validation                                                          */
/* ------------------------------------------------------------------ */
$errors = [];

if ($building_number === '') $errors['building_number'] = 'Shop/Building Number is required.';
if ($street_name     === '') $errors['street_name']     = 'Street/Road Name is required.';
if ($area_locality   === '') $errors['area_locality']   = 'Area/Locality is required.';
if ($city            === '') $errors['city']            = 'City is required.';
if ($state           === '') $errors['state']           = 'State is required.';
if ($pincode         === '') {
    $errors['pincode'] = 'Pincode is required.';
} elseif (!preg_match('/^[0-9]{6}$/', $pincode)) {
    $errors['pincode'] = 'Pincode must be exactly 6 digits.';
}

if ($errors) {
    fail('Validation failed. Please fix the errors.', 422, $errors);
}

/* ------------------------------------------------------------------ */
/*  Salesman ID resolve karo                                            */
/* ------------------------------------------------------------------ */
$salesman_id = 0;

if ($userType === 'salesman') {
    // Session salesman ka apna ID nikalo
    $sm = $db->prepare("SELECT id FROM salesman WHERE user_id = ? LIMIT 1");
    $sm->bind_param('i', $uid);
    $sm->execute();
    $smRow = $sm->get_result()->fetch_assoc();
    $sm->close();

    if (!$smRow) {
        fail('Salesman profile not found for this account.', 404);
    }
    $salesman_id = (int)$smRow['id'];

    // Salesman sirf apne assigned retailer ka address update kar sakta hai
    $chk = $db->prepare(
        "SELECT id FROM vendor_data_sheet WHERE id = ? AND salesman_id = ? LIMIT 1"
    );
    $chk->bind_param('ii', $retailer_id, $salesman_id);
    $chk->execute();
    $chkRow = $chk->get_result()->fetch_assoc();
    $chk->close();

    if (!$chkRow) {
        fail('This retailer is not assigned to you, or does not exist.', 403);
    }

} else {
    // Admin / Distributor / TL — koi bhi retailer ka address update kar sakte hain
    // Pehle check karo retailer exist karta hai
    $chk = $db->prepare("SELECT id, salesman_id FROM vendor_data_sheet WHERE id = ? LIMIT 1");
    $chk->bind_param('i', $retailer_id);
    $chk->execute();
    $chkRow = $chk->get_result()->fetch_assoc();
    $chk->close();

    if (!$chkRow) {
        fail('Retailer/Vendor not found with the given retailer_id.', 404);
    }

    // Agar assigned_salesman_id diya hai toh woh use karo
    if (!empty($body['assigned_salesman_id'])) {
        $newSalesmanId = (int)$body['assigned_salesman_id'];

        // Validate: salesman exist karta hai?
        $sv = $db->prepare("SELECT id FROM salesman WHERE id = ? LIMIT 1");
        $sv->bind_param('i', $newSalesmanId);
        $sv->execute();
        $svRow = $sv->get_result()->fetch_assoc();
        $sv->close();

        if (!$svRow) {
            fail('assigned_salesman_id is invalid. No salesman found with this ID.', 422);
        }
        $salesman_id = $newSalesmanId;
    } else {
        // Existing salesman_id retain karo
        $salesman_id = (int)($chkRow['salesman_id'] ?? 0);
    }
}

/* ------------------------------------------------------------------ */
/*  Full address string compile karo                                    */
/* ------------------------------------------------------------------ */
$landmarkPart = $landmark !== '' ? "$landmark, " : '';
$full_address = trim("$building_number, $street_name, {$landmarkPart}$area_locality, $city, $state - $pincode, $country");

/* ------------------------------------------------------------------ */
/*  DB Update — vendor_data_sheet                                       */
/* ------------------------------------------------------------------ */
$db->begin_transaction();
try {
    $stmt = $db->prepare(
        "UPDATE vendor_data_sheet SET
            building_number  = ?,
            street_name      = ?,
            landmark         = ?,
            area_locality    = ?,
            city             = ?,
            state            = ?,
            pincode          = ?,
            country          = ?,
            full_address     = ?,
            exact_location   = ?,
            latitude         = ?,
            longitude        = ?,
            gps_coordinates  = ?,
            area_territory   = ?,
            salesman_id      = ?
         WHERE id = ?"
    );

    $stmt->bind_param(
        'ssssssssssddssii',
        $building_number,
        $street_name,
        $landmark,
        $area_locality,
        $city,
        $state,
        $pincode,
        $country,
        $full_address,
        $full_address,   // exact_location = same compiled string
        $latitude,
        $longitude,
        $gps_coordinates,
        $area_territory,
        $salesman_id,
        $retailer_id
    );

    $stmt->execute();
    $affected = $stmt->affected_rows;
    $stmt->close();

    $db->commit();
} catch (Throwable $e) {
    $db->rollback();
    throw $e;
}

if ($affected === 0) {
    fail('No record was updated. Check retailer_id or data may already be same.', 409);
}

/* ------------------------------------------------------------------ */
/*  Response                                                            */
/* ------------------------------------------------------------------ */
ok([
    'retailer_id'  => $retailer_id,
    'salesman_id'  => $salesman_id,
    'full_address' => $full_address,
    'latitude'     => $latitude,
    'longitude'    => $longitude,
    'city'         => $city,
    'state'        => $state,
    'pincode'      => $pincode,
], 'Address assigned successfully.');

