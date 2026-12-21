<?php
header('Content-Type: text/plain');
echo "this file : " . __DIR__ . "\n";
echo "docroot   : " . ($_SERVER['DOCUMENT_ROOT'] ?? '') . "\n\n";

$dir = __DIR__;
for ($i = 0; $i < 8; $i++) {
    $p = $dir . '/secrets/firebase-service-account.json';
    echo "try: $p => " . (is_file($p) ? 'FOUND' : 'no') . "\n";
    if (is_file($p)) {
        echo "readable : " . (is_readable($p) ? 'yes' : 'NO') . "\n";
        $j = json_decode(file_get_contents($p), true);
        echo "project  : " . ($j['project_id'] ?? 'bad json') . "\n";
        break;
    }
    $dir = dirname($dir);
}
echo "\nopen_basedir: " . (ini_get('open_basedir') ?: 'none') . "\n";