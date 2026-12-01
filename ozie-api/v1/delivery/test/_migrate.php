<?php
if (!defined('OZIE_API')) { http_response_code(403); exit; }

/**
 * Adds the delivery-tracking columns to Distributor_test_assignments if they
 * are missing (same as sql/delivery_tracking.sql).
 *
 * - Runs the check once, then drops a marker file so later requests do NOTHING
 *   (no extra query, no connection held longer).
 * - GET_LOCK so only ONE request runs the ALTER; the others skip instead of
 *   queueing on the table lock (that pile-up causes "Too many connections").
 * - Never throws: a failed migration must not break the endpoint.
 * Needs ALTER privilege on the DB user; otherwise run the .sql by hand.
 */
function ensure_delivery_tracking_schema(mysqli $db): void
{
    static $done = false;
    if ($done) return;
    $done = true;

    $flag = rtrim(sys_get_temp_dir(), '/\\') . '/ozie_delivery_schema_v2.ok';
    if (is_file($flag)) return;

    $locked = false;
    try {
        $r = $db->query("SELECT GET_LOCK('ozie_delivery_schema', 0) AS l");
        $row = $r ? $r->fetch_assoc() : null;
        if ($r) $r->free();
        if (!$row || (int)$row['l'] !== 1) return; // another request is migrating
        $locked = true;

        $load = function () use ($db): array {
            $cols = [];
            $r = $db->query("SHOW COLUMNS FROM `Distributor_test_assignments`");
            if ($r) {
                while ($x = $r->fetch_assoc()) $cols[$x['Field']] = $x['Type'];
                $r->free();
            }
            return $cols;
        };

        $cols = $load();
        if (!$cols) return;

        if (isset($cols['delivery_status']) && stripos($cols['delivery_status'], "'Started'") === false) {
            $db->query("ALTER TABLE `Distributor_test_assignments`
                        MODIFY `delivery_status` ENUM('Assigned','Started','Delivered') NOT NULL DEFAULT 'Assigned'");
        }

        $add = [
            'started_at'    => "DATETIME DEFAULT NULL",
            'start_lat'     => "DECIMAL(10,7) DEFAULT NULL",
            'start_lng'     => "DECIMAL(10,7) DEFAULT NULL",
            'cur_lat'       => "DECIMAL(10,7) DEFAULT NULL",
            'cur_lng'       => "DECIMAL(10,7) DEFAULT NULL",
            'cur_heading'   => "SMALLINT DEFAULT NULL",
            'cur_at'        => "DATETIME DEFAULT NULL",
            'delivered_lat' => "DECIMAL(10,7) DEFAULT NULL",
            'delivered_lng' => "DECIMAL(10,7) DEFAULT NULL",
            'distance_m'    => "INT UNSIGNED NOT NULL DEFAULT 0",
            'duration_s'    => "INT UNSIGNED NOT NULL DEFAULT 0",
        ];
        foreach ($add as $name => $def) {
            if (!isset($cols[$name])) {
                $db->query("ALTER TABLE `Distributor_test_assignments` ADD COLUMN `$name` $def");
            }
        }

        $db->query("CREATE TABLE IF NOT EXISTS `Distributor_test_track_points` (
          `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          `assignment_id` INT UNSIGNED NOT NULL,
          `delivery_boy_id` INT UNSIGNED NOT NULL,
          `lat` DECIMAL(10,7) NOT NULL,
          `lng` DECIMAL(10,7) NOT NULL,
          `heading` SMALLINT DEFAULT NULL,
          `recorded_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (`id`),
          KEY `idx_assignment` (`assignment_id`, `id`),
          KEY `idx_boy_day` (`delivery_boy_id`, `recorded_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");

        // all there now? -> remember it, never check again
        $after = $load();
        $ok = stripos($after['delivery_status'] ?? '', "'Started'") !== false;
        foreach ($add as $name => $_) if (!isset($after[$name])) $ok = false;
        $t = $db->query("SHOW TABLES LIKE 'Distributor_test_track_points'");
        if (!$t || $t->num_rows === 0) $ok = false;
        if ($t) $t->free();
        if ($ok) @file_put_contents($flag, '1');
    } catch (Throwable $e) {
        // ignore: endpoint keeps working; run sql/delivery_tracking.sql by hand
    } finally {
        if ($locked) {
            try { $db->query("DO RELEASE_LOCK('ozie_delivery_schema')"); } catch (Throwable $e) {}
        }
    }
}
