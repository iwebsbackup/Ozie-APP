<?php
require_once __DIR__ . '/../../core/distributor_mobile_helpers.php';

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'POST') {
    fail('Method not allowed.', 405);
}

$user = require_auth();
if (strtolower(trim((string)($user['user_type'] ?? ''))) !== 'salesman') {
    fail('Only salesman accounts can submit retailer forms.', 403);
}

$db = db();
$salesmanColumns = dist_mobile_table_columns($db, 'salesman');
if (!isset($salesmanColumns['id'], $salesmanColumns['user_id'])) {
    fail('Salesman profile table is not available.', 503);
}

$salesmanSelect = ['id'];
foreach (['name', 'distributor_id'] as $optionalColumn) {
    if (isset($salesmanColumns[$optionalColumn])) $salesmanSelect[] = $optionalColumn;
}
$uid = (int)($user['id'] ?? 0);
$stmt = $db->prepare(
    'SELECT ' . implode(', ', $salesmanSelect) . ' FROM salesman WHERE user_id = ? LIMIT 1'
);
$stmt->bind_param('i', $uid);
$stmt->execute();
$salesman = $stmt->get_result()->fetch_assoc();
$stmt->close();
if (!$salesman) fail('Salesman profile was not found for this account.', 403);
$salesmanId = (int)$salesman['id'];
$salesmanName = trim((string)($salesman['name'] ?? $user['name'] ?? ''));
$distributorId = (int)($salesman['distributor_id'] ?? 0);

if (($_SERVER['CONTENT_TYPE'] ?? '') === '') {
    fail('Form data is required.', 422);
}

$value = static function (string $key, string $default = ''): string {
    $raw = $_POST[$key] ?? $default;
    return is_scalar($raw) ? trim((string)$raw) : $default;
};
$listValue = static function (string $key) use ($value): array {
    $raw = $value($key, '[]');
    $decoded = json_decode($raw, true);
    if (!is_array($decoded)) return [];
    return array_values(array_filter(array_map(
        static fn($item): string => is_scalar($item) ? trim((string)$item) : '',
        $decoded
    ), static fn(string $item): bool => $item !== ''));
};

$shopName = $value('shop_name');
$licenseName = $value('license_retailer_name');
$licenseNumber = $value('license_number');
$contact = preg_replace('/\D+/', '', $value('contact_number'));
$alternateContact = preg_replace('/\D+/', '', $value('alternate_contact_number'));
$email = $value('email');
$city = $value('city');
$state = $value('state');
$pincode = $value('pincode');
$country = $value('country', 'India');
$building = $value('building_number');
$street = $value('street_name');
$locality = $value('area_locality');
$latitude = (float)$value('latitude', '0');
$longitude = (float)$value('longitude', '0');
$brands = $listValue('most_selling_brands');
$categories = $listValue('category_preference');
$errors = [];

if ($shopName === '') $errors['shop_name'] = 'Shop name is required.';
if ($licenseName === '') $errors['license_retailer_name'] = 'License retailer name is required.';
if ($licenseNumber === '') $errors['license_number'] = 'License number is required.';
if (!preg_match('/^[0-9]{10}$/', $contact)) $errors['contact_number'] = 'Contact number must be 10 digits.';
if ($alternateContact !== '' && !preg_match('/^[0-9]{10}$/', $alternateContact)) {
    $errors['alternate_contact_number'] = 'Alternate contact number must be 10 digits.';
}
if ($email !== '' && !filter_var($email, FILTER_VALIDATE_EMAIL)) $errors['email'] = 'Email address is invalid.';
if ($building === '') $errors['building_number'] = 'Building number is required.';
if ($street === '') $errors['street_name'] = 'Street name is required.';
if ($locality === '') $errors['area_locality'] = 'Area/locality is required.';
if ($city === '') $errors['city'] = 'City is required.';
if ($state === '') $errors['state'] = 'State is required.';
if ($pincode === '') $errors['pincode'] = 'Pincode is required.';
if (strcasecmp($country, 'India') === 0 && !preg_match('/^[0-9]{6}$/', $pincode)) {
    $errors['pincode'] = 'Pincode must be 6 digits.';
}
if (!filter_var($_POST['confirm_location_chk'] ?? false, FILTER_VALIDATE_BOOLEAN)) {
    $errors['confirm_location_chk'] = 'Please confirm the retailer location.';
}
if ($latitude < -90 || $latitude > 90 || $longitude < -180 || $longitude > 180) {
    $errors['location'] = 'Location coordinates are invalid.';
}
if (!$brands) $errors['most_selling_brands'] = 'Add at least one most-selling brand.';
if ($errors) fail(reset($errors), 422, $errors);

$tableColumns = dist_mobile_table_columns($db, 'vendor_data_sheet');
if (!$tableColumns) fail('Retailer form history table is not available.', 503);
foreach (['salesman_id', 'shop_name', 'contact_number'] as $requiredColumn) {
    if (!isset($tableColumns[$requiredColumn])) {
        fail('Retailer form history table is missing required columns.', 503);
    }
}

if (isset($tableColumns['license_number'])) {
    $duplicate = $db->prepare('SELECT id FROM vendor_data_sheet WHERE license_number = ? LIMIT 1');
    $duplicate->bind_param('s', $licenseNumber);
    $duplicate->execute();
    $hasDuplicate = (bool)$duplicate->get_result()->fetch_assoc();
    $duplicate->close();
    if ($hasDuplicate) fail('This license number is already registered.', 409);
}
if (isset($tableColumns['contact_number'])) {
    $duplicate = $db->prepare('SELECT id FROM vendor_data_sheet WHERE contact_number = ? LIMIT 1');
    $duplicate->bind_param('s', $contact);
    $duplicate->execute();
    $hasDuplicate = (bool)$duplicate->get_result()->fetch_assoc();
    $duplicate->close();
    if ($hasDuplicate) fail('This contact number is already registered.', 409);
}

$uploadDir = (string)config('uploads_dir', dirname(__DIR__, 3) . '/uploads/retailers/');
$uploadDir = rtrim($uploadDir, '/\\') . '/';
if (!is_dir($uploadDir) && !@mkdir($uploadDir, 0755, true)) {
    fail('Photo upload directory is unavailable.', 500);
}
$savedFiles = [];
$saveImage = static function (string $field) use ($uploadDir, &$savedFiles): ?string {
    if (!isset($_FILES[$field]) || !is_array($_FILES[$field])) return null;
    $file = $_FILES[$field];
    $error = (int)($file['error'] ?? UPLOAD_ERR_NO_FILE);
    if ($error === UPLOAD_ERR_NO_FILE) return null;
    if ($error !== UPLOAD_ERR_OK) throw new RuntimeException('Photo upload failed.', 422);
    if (!is_uploaded_file((string)($file['tmp_name'] ?? ''))) {
        throw new RuntimeException('Invalid photo upload.', 422);
    }
    if ((int)($file['size'] ?? 0) > 4 * 1024 * 1024) {
        throw new RuntimeException('Each photo must be 4 MB or smaller.', 422);
    }

    $mime = (new finfo(FILEINFO_MIME_TYPE))->file((string)$file['tmp_name']);
    $extensions = ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp'];
    if (!isset($extensions[$mime])) {
        throw new RuntimeException('Only JPG, PNG, or WEBP photos are allowed.', 422);
    }
    $filename = 'salesman_' . bin2hex(random_bytes(10)) . '.' . $extensions[$mime];
    if (!move_uploaded_file((string)$file['tmp_name'], $uploadDir . $filename)) {
        throw new RuntimeException('Could not save uploaded photo.', 500);
    }
    $relative = 'uploads/retailers/' . $filename;
    $savedFiles[] = $uploadDir . $filename;
    return $relative;
};

try {
    $licensePhoto = $saveImage('license_photo') ?? '';
    $shopPhotos = [];
    for ($i = 0; $i < 5; $i++) {
        $photo = $saveImage('shop_photo_' . $i);
        if ($photo !== null) $shopPhotos[] = $photo;
    }
} catch (RuntimeException $e) {
    foreach ($savedFiles as $savedFile) @unlink($savedFile);
    fail($e->getMessage(), $e->getCode() === 500 ? 500 : 422);
}

$operatorName = $value('shop_operator_name');
$operatorNumber = preg_replace('/\D+/', '', $value('shop_operator_number'));
$gps = $latitude != 0.0 || $longitude != 0.0 ? $latitude . ',' . $longitude : '';
$fullAddress = $value('full_address');
if ($fullAddress === '') {
    $fullAddress = implode(', ', array_filter([
        $building, $street, $value('landmark'), $locality, $city, $state, $pincode, $country,
    ], static fn(string $part): bool => $part !== ''));
}
$scoreKeys = [
    'stock_holding_capacity',
    'purchasing_capacity',
    'payment_behavior',
    'our_brand_visibility',
    'support_towards_brand',
];
$scores = [];
foreach ($scoreKeys as $key) {
    $score = (int)$value($key, '0');
    if ($score < 0 || $score > 5) {
        foreach ($savedFiles as $savedFile) @unlink($savedFile);
        fail('Scores must be between 0 and 5.', 422, [$key => 'Invalid score.']);
    }
    $scores[$key] = $score;
}
$totalScore = array_sum($scores);

$row = [
    'salesman_id' => $salesmanId,
    'distributor_id' => $distributorId,
    'salesman_name' => $salesmanName,
    'license_vendor_name' => $licenseName,
    'license_retailer_name' => $licenseName,
    'license_number' => $licenseNumber,
    'shop_name' => $shopName,
    'contact_number' => $contact,
    'alternate_contact_number' => $alternateContact,
    'email' => $email,
    'shop_operator_name' => $operatorName,
    'shop_operator_number' => $operatorNumber,
    'salesman_contact_number' => $operatorNumber,
    'area_territory' => $value('area_territory'),
    'outlet_type' => $value('outlet_type', 'Retail'),
    'building_number' => $building,
    'street_name' => $street,
    'landmark' => $value('landmark'),
    'area_locality' => $locality,
    'city' => $city,
    'state' => $state,
    'pincode' => $pincode,
    'country' => $country,
    'full_address' => $fullAddress,
    'exact_location' => $fullAddress,
    'latitude' => $latitude,
    'longitude' => $longitude,
    'gps_coordinates' => $gps,
    'most_selling_brands' => json_encode($brands, JSON_UNESCAPED_UNICODE),
    'category_preference' => json_encode($categories, JSON_UNESCAPED_UNICODE),
    'avg_monthly_purchase_cases' => max(0, (int)$value('avg_monthly_purchase_cases', '0')),
    'stock_holding_capacity' => $scores['stock_holding_capacity'],
    'purchasing_capacity' => $scores['purchasing_capacity'],
    'payment_behavior' => $scores['payment_behavior'],
    'our_brand_visibility' => $scores['our_brand_visibility'],
    'support_towards_brand' => $scores['support_towards_brand'],
    'total_score' => $totalScore,
    'average_score' => number_format($totalScore / count($scores), 2, '.', ''),
    'final_status' => 'submitted',
    'tl_review_status' => 'pending',
    'distributor_status' => 'pending',
    'license_photo' => $licensePhoto,
    'shop_photos' => json_encode($shopPhotos, JSON_UNESCAPED_SLASHES),
    'created_at' => date('Y-m-d H:i:s'),
    'submitted_at' => date('Y-m-d H:i:s'),
];
$row = array_intersect_key($row, $tableColumns);
$columns = array_keys($row);
$quotedColumns = array_map(static fn(string $column): string => '`' . $column . '`', $columns);
$placeholders = implode(',', array_fill(0, count($columns), '?'));
$sql = 'INSERT INTO vendor_data_sheet (' . implode(',', $quotedColumns) . ') VALUES (' . $placeholders . ')';
$params = array_values(array_map(static fn($v): string => (string)$v, array_values($row)));

$db->begin_transaction();
try {
    $insert = $db->prepare($sql);
    dist_mobile_bind($insert, str_repeat('s', count($params)), $params);
    $insert->execute();
    $vendorId = (int)$db->insert_id;
    $insert->close();
    $db->commit();
} catch (Throwable $e) {
    $db->rollback();
    foreach ($savedFiles as $savedFile) @unlink($savedFile);
    throw $e;
}

ok(['vendor_id' => $vendorId], 'Retailer form submitted successfully.', 201);
