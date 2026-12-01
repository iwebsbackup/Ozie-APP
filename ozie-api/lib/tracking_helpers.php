<?php
// Tracking helpers ported from web view-reports.php (haversine + day-track builder).
if (!defined('OZIE_API')) { http_response_code(403); exit; }
if (!function_exists("haversineDistance")) {
function haversineDistance($lat1, $lon1, $lat2, $lon2)
{
    $earthRadius = 6371; // kilometers
    $dLat = deg2rad($lat2 - $lat1);
    $dLon = deg2rad($lon2 - $lon1);
    $a = sin($dLat / 2) * sin($dLat / 2) + cos(deg2rad($lat1)) * cos(deg2rad($lat2)) * sin($dLon / 2) * sin($dLon / 2);
    $c = 2 * atan2(sqrt($a), sqrt(1 - $a));
    return $earthRadius * $c;
}
}
function trk_formatDuration($mins)
{
    $mins = (int) round($mins);
    $h = intdiv($mins, 60);
    $m = $mins % 60;
    return $h > 0 ? "{$h}h {$m}m" : "{$m}m";
}

function trk_vendorAddress(array $r)
{
    foreach (['full_address', 'exact_location'] as $k) {
        if (!empty($r[$k]))
            return trim((string) $r[$k]);
    }
    $parts = [];
    foreach (['building_number', 'street_name', 'landmark', 'area_locality', 'city', 'state', 'pincode'] as $k) {
        if (!empty($r[$k]))
            $parts[] = trim((string) $r[$k]);
    }
    return implode(', ', $parts);
}

// visit rows only carry shop_name -> look the shop up in vendor_data_sheet
// to get its full address + map pin (SELECT * so a missing column never breaks it)
function trk_vendorMap($db, array $visitRows)
{
    $names = [];
    foreach ($visitRows as $v) {
        $n = strtolower(trim((string) ($v['shop_name'] ?? '')));
        if ($n !== '')
            $names[$n] = true;
    }
    if (!$names)
        return [];
    $out = [];
    try {
        foreach (array_chunk(array_keys($names), 200) as $chunk) {
            $ph = implode(',', array_fill(0, count($chunk), '?'));
            $st = $db->prepare("SELECT * FROM vendor_data_sheet WHERE LOWER(TRIM(shop_name)) IN ($ph)");
            $st->bind_param(str_repeat('s', count($chunk)), ...$chunk);
            $st->execute();
            $rs = $st->get_result();
            while ($rs && ($r = $rs->fetch_assoc())) {
                $k = strtolower(trim((string) $r['shop_name']));
                if (!isset($out[$k]))
                    $out[$k] = $r;
            }
            $st->close();
        }
    } catch (\Throwable $e) { /* no vendor table / column -> address simply stays empty */
    }
    return $out;
}

function trk_buildDayTrack($date, array $rows, array $visits, array $vendors = [])
{
    $MAX_ACCURACY_M = 50.0;   // phone GPS is rarely < 10m, so 50m is a sane cut-off
    $MIN_STEP_KM = 0.020;  // ignore moves < 20m (stationary jitter)
    $MAX_SPEED_MS = 35.0;   // 126 km/h => impossible jump
    $GAP_SEC = 240;    // heartbeat is 45s, so >4 min silence = offline / new segment
    $SPIKE_KM = 0.25;   // isolated jump > 250 m that comes straight back = GPS spike

    // 0) ONLINE / OFFLINE sessions  (every ping counts, any accuracy)
    $allTs = [];
    foreach ($rows as $r) {
        $t = strtotime($r['created_at']);
        if ($t)
            $allTs[] = $t;
    }
    sort($allTs);
    $sessions = [];
    foreach ($allTs as $t) {
        $n = count($sessions);
        if ($n && ($t - $sessions[$n - 1]['to_ts']) <= $GAP_SEC) {
            $sessions[$n - 1]['to_ts'] = $t;
        } else {
            $sessions[] = ['from_ts' => $t, 'to_ts' => $t];
        }
    }
    $nowTs = time();
    $onlineMins = 0;
    foreach ($sessions as &$ss) {
        $ss['from_time'] = date('h:i A', $ss['from_ts']);
        $ss['to_time'] = date('h:i A', $ss['to_ts']);
        $ss['from_full'] = date('h:i:s A', $ss['from_ts']);
        $ss['to_full'] = date('h:i:s A', $ss['to_ts']);
        $ss['duration'] = trk_formatDuration(($ss['to_ts'] - $ss['from_ts']) / 60);
        $ss['live'] = ($date === date('Y-m-d') && ($nowTs - $ss['to_ts']) <= 120);
        $onlineMins += ($ss['to_ts'] - $ss['from_ts']) / 60;
    }
    unset($ss);

    // 1) accuracy-filtered raw points
    // Strict 50 m first. If that leaves (almost) nothing although pings exist
    // (bad-GPS day / indoor / new phone) relax the limit step by step, so the day
    // is never shown blank. The threshold actually used is reported in 'debug'.
    $accStats = ['min' => null, 'max' => null, 'sum' => 0.0, 'n' => 0];
    foreach ($rows as $r) {
        $a0 = isset($r['accuracy']) ? (float) $r['accuracy'] : 0.0;
        $accStats['min'] = ($accStats['min'] === null) ? $a0 : min($accStats['min'], $a0);
        $accStats['max'] = ($accStats['max'] === null) ? $a0 : max($accStats['max'], $a0);
        $accStats['sum'] += $a0;
        $accStats['n']++;
    }
    $raw = [];
    $maxSpeedKmh = 0.0;
    $accUsed = $MAX_ACCURACY_M;
    foreach ([$MAX_ACCURACY_M, 150.0, 500.0, 1e9] as $accLimit) {
        $raw = [];
        $maxSpeedKmh = 0.0;
        foreach ($rows as $r) {
            $acc = isset($r['accuracy']) ? (float) $r['accuracy'] : 0.0;
            if ($acc > $accLimit)
                continue;
            $spd = isset($r['speed']) ? (float) $r['speed'] : 0.0;
            if ($spd > $maxSpeedKmh && $spd < 130)
                $maxSpeedKmh = $spd;
            $raw[] = ['lat' => (float) $r['latitude'], 'lng' => (float) $r['longitude'], 'ts' => strtotime($r['created_at'])];
        }
        $accUsed = $accLimit;
        if (count($raw) >= 2 || count($rows) < 2)
            break;
    }
    $dbgRawAfterAcc = count($raw);

    // 1b) isolated GPS spikes (A -> X -> A) are dropped => no straight "rays" across the map
    $nr = count($raw);
    if ($nr > 2) {
        $clean = [$raw[0]];
        for ($i = 1; $i < $nr - 1; $i++) {
            $dPrev = haversineDistance($raw[$i - 1]['lat'], $raw[$i - 1]['lng'], $raw[$i]['lat'], $raw[$i]['lng']);
            $dNext = haversineDistance($raw[$i]['lat'], $raw[$i]['lng'], $raw[$i + 1]['lat'], $raw[$i + 1]['lng']);
            $dSkip = haversineDistance($raw[$i - 1]['lat'], $raw[$i - 1]['lng'], $raw[$i + 1]['lat'], $raw[$i + 1]['lng']);
            if ($dPrev > $SPIKE_KM && $dNext > $SPIKE_KM && $dSkip < min($dPrev, $dNext) / 2)
                continue;
            $clean[] = $raw[$i];
        }
        $clean[] = $raw[$nr - 1];
        $raw = $clean;
    }

    // 2) drawn path + distance
    // Line is only drawn between pings that are close in TIME. A long silence
    // (other phone / app killed / offline) starts a NEW segment -> no fake line
    // from an old far-away point to the current position.
    $path = [];
    $segments = [];
    $curSeg = [];
    $distance = 0.0;
    $last = null;
    $prevTs = null;           // ts of previous raw ping (accepted or not)
    $skipStreak = 0;
    foreach ($raw as $p) {
        $gap = ($prevTs !== null && ($p['ts'] - $prevTs) > $GAP_SEC);
        $prevTs = $p['ts'];
        if ($last === null || $gap) {
            if (count($curSeg) > 1)
                $segments[] = $curSeg;
            $curSeg = [[$p['lng'], $p['lat']]];
            $path[] = [$p['lng'], $p['lat']];
            $last = $p;
            $skipStreak = 0;
            continue;
        }
        $d = haversineDistance($last['lat'], $last['lng'], $p['lat'], $p['lng']);
        $dt = $p['ts'] - $last['ts'];
        if ($dt > 0 && ($d * 1000 / $dt) > $MAX_SPEED_MS) {
            // GPS spike. If it keeps "jumping" the anchor itself was the bad point -> re-anchor.
            if (++$skipStreak > 5) {
                $last = $p;
                $skipStreak = 0;
            }
            continue;
        }
        $skipStreak = 0;
        if ($d < $MIN_STEP_KM)
            continue;
        $distance += $d;
        $path[] = [$p['lng'], $p['lat']];
        $curSeg[] = [$p['lng'], $p['lat']];
        $last = $p;
    }
    if (count($curSeg) > 1)
        $segments[] = $curSeg;

    /* ------------------------------------------------------------------
     * HALTS (stops) -- DISABLED FOR NOW. Re-enable by removing this comment
     * and the "$stops = []; $stopMins = 0;" line below.
     * ------------------------------------------------------------------
    $STOP_RADIUS_KM = 0.040;  // stay within 40m ...
    $STOP_MIN_SEC   = 300;    // ... for 5+ minutes = a stop
    $stops = [];
    $closeCluster = function ($startIdx, $endIdx) use (&$stops, $raw, $STOP_MIN_SEC) {
        $span = $raw[$endIdx]['ts'] - $raw[$startIdx]['ts'];
        if ($span >= $STOP_MIN_SEC) {
            $stops[] = [
                'lat' => $raw[$startIdx]['lat'], 'lng' => $raw[$startIdx]['lng'],
                'ts' => $raw[$startIdx]['ts'],
                'from_time' => date('h:i A', $raw[$startIdx]['ts']),
                'to_time' => date('h:i A', $raw[$endIdx]['ts']),
                'mins' => (int)round($span / 60),
                'duration' => trk_formatDuration($span / 60),
            ];
        }
    };
    $n = count($raw);
    if ($n > 0) {
        $s = 0;
        for ($i = 1; $i < $n; $i++) {
            $d = haversineDistance($raw[$s]['lat'], $raw[$s]['lng'], $raw[$i]['lat'], $raw[$i]['lng']);
            if ($d > $STOP_RADIUS_KM) { $closeCluster($s, $i - 1); $s = $i; }
        }
        $closeCluster($s, $n - 1);
    }
    $stopMins = array_sum(array_column($stops, 'mins'));
    ------------------------------------------------------------------ */
    $stops = [];
    $stopMins = 0;

    $n = count($raw);
    $startTs = $n ? $raw[0]['ts'] : null;
    $endTs = $n ? $raw[$n - 1]['ts'] : null;
    $durMins = $n ? max(0, ($endTs - $startTs) / 60) : 0;
    $moveMins = max(0, $onlineMins > 0 ? $onlineMins : $durMins);
    $avgSpeed = $moveMins > 0 ? round($distance / ($moveMins / 60), 1) : 0;

    // visit table column names for coordinates are not fixed -> detect
    $pick = function ($row, array $keys) {
        foreach ($keys as $k) {
            if (isset($row[$k]) && $row[$k] !== '' && is_numeric($row[$k]))
                return (float) $row[$k];
        }
        return null;
    };
    $visitOut = [];
    foreach ($visits as $v) {
        $vTs = strtotime($v['visit_date']);
        $vLat = $pick($v, ['latitude', 'lat']);
        $vLng = $pick($v, ['longitude', 'lng']);
        $ven = $vendors[strtolower(trim((string) ($v['shop_name'] ?? '')))] ?? null;

        // address: visit row first, else from the shop master (vendor_data_sheet)
        $addr = '';
        foreach (['address', 'shop_address', 'full_address', 'visit_address', 'location'] as $k) {
            if (!empty($v[$k]) && !is_numeric($v[$k])) {
                $addr = trim((string) $v[$k]);
                break;
            }
        }
        if ($addr === '' && $ven)
            $addr = trk_vendorAddress($ven);

        // map pin: visit coordinates > shop master coordinates > GPS point closest in time (15 min)
        if (($vLat === null || $vLng === null) && $ven) {
            $a = $pick($ven, ['latitude', 'lat']);
            $b = $pick($ven, ['longitude', 'lng']);
            if ($a && $b) {
                $vLat = $a;
                $vLng = $b;
            }
        }
        if ($vLat === null || $vLng === null) {
            $vLat = $vLng = null;
            $bestDiff = 900;
            foreach ($raw as $rp) {
                $diff = abs($rp['ts'] - $vTs);
                if ($diff < $bestDiff) {
                    $bestDiff = $diff;
                    $vLat = $rp['lat'];
                    $vLng = $rp['lng'];
                }
            }
        }
        $visitOut[] = [
            'ts' => $vTs,
            'date' => date('d-m-Y', $vTs),
            'time' => date('h:i A', $vTs),
            'time_full' => date('h:i:s A', $vTs),
            'shop' => $v['shop_name'] ?? '',
            'address' => $addr,
            'purpose' => str_replace('_', ' ', (string) ($v['visit_purpose'] ?? '')),
            'purpose_key' => $v['visit_purpose'] ?? '',
            'amount' => (float) ($v['amount'] ?? 0),
            'lat' => $vLat,
            'lng' => $vLng,
        ];
    }

    return [
        // 🐞 per-day diagnostics (shown in the [MAP] debug log in the browser)
        'debug' => [
            'rows_in_db' => count($rows),
            'first_row' => $rows ? $rows[0]['created_at'] : null,
            'last_row' => $rows ? $rows[count($rows) - 1]['created_at'] : null,
            'acc_min' => $accStats['min'],
            'acc_max' => $accStats['max'],
            'acc_avg' => $accStats['n'] ? round($accStats['sum'] / $accStats['n'], 1) : null,
            'acc_limit_used_m' => ($accUsed >= 1e9 ? 'none' : $accUsed),
            'after_accuracy_filter' => $dbgRawAfterAcc,
            'after_spike_filter' => $n,
            'path_points' => count($path),
            'segments' => count($segments),
            'visits_rows' => count($visits),
            'visits_with_pin' => count(array_filter($visitOut, function ($x) {
                return $x['lat'] !== null && $x['lng'] !== null;
            })),
        ],
        'date' => $date,
        'date_dmy' => date('d-m-Y', strtotime($date)),
        'has_data' => ($n > 0 || count($visitOut) > 0 || count($sessions) > 0),
        'ping_count' => $n,
        'path' => $path,
        'segments' => $segments,
        'distance_km' => round($distance, 2),
        'start_ts' => $startTs,
        'end_ts' => $endTs,
        'start_time' => $startTs ? date('h:i A', $startTs) : null,
        'end_time' => $endTs ? date('h:i A', $endTs) : null,
        'start' => $n ? [
            'lat' => $raw[0]['lat'],
            'lng' => $raw[0]['lng'],
            'ts' => $startTs,
            'date' => date('d-m-Y', $startTs),
            'time' => date('h:i:s A', $startTs),
        ] : null,
        'duration' => trk_formatDuration($durMins),
        'sessions' => $sessions,
        'online_total' => trk_formatDuration($onlineMins),
        'stops' => $stops,
        'stop_total' => trk_formatDuration($stopMins),
        'avg_speed' => $avgSpeed,
        'max_speed' => round($maxSpeedKmh, 1),
        'visits' => $visitOut,
    ];
}
