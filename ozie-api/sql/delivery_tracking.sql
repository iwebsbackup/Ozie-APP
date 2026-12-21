-- Delivery tracking (Start Delivery -> live route -> Mark Delivered).
-- Run ONCE on the DB after distributor_test_tables.sql.
ALTER TABLE `Distributor_test_assignments`
  MODIFY `delivery_status` ENUM('Assigned','Started','Delivered') NOT NULL DEFAULT 'Assigned',
  ADD COLUMN `started_at`    DATETIME      DEFAULT NULL AFTER `assigned_at`,
  ADD COLUMN `start_lat`     DECIMAL(10,7) DEFAULT NULL AFTER `started_at`,
  ADD COLUMN `start_lng`     DECIMAL(10,7) DEFAULT NULL AFTER `start_lat`,
  ADD COLUMN `cur_lat`       DECIMAL(10,7) DEFAULT NULL AFTER `start_lng`,
  ADD COLUMN `cur_lng`       DECIMAL(10,7) DEFAULT NULL AFTER `cur_lat`,
  ADD COLUMN `cur_heading`   SMALLINT      DEFAULT NULL AFTER `cur_lng`,
  ADD COLUMN `cur_at`        DATETIME      DEFAULT NULL AFTER `cur_heading`,
  ADD COLUMN `delivered_lat` DECIMAL(10,7) DEFAULT NULL AFTER `delivered_at`,
  ADD COLUMN `delivered_lng` DECIMAL(10,7) DEFAULT NULL AFTER `delivered_lat`,
  ADD COLUMN `distance_m`    INT UNSIGNED  NOT NULL DEFAULT 0 AFTER `delivered_lng`,
  ADD COLUMN `duration_s`    INT UNSIGNED  NOT NULL DEFAULT 0 AFTER `distance_m`;

-- GPS breadcrumbs of a trip (distributor live path + history)
CREATE TABLE IF NOT EXISTS `Distributor_test_track_points` (
  `id`              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `assignment_id`   INT UNSIGNED NOT NULL,
  `delivery_boy_id` INT UNSIGNED NOT NULL,
  `lat`             DECIMAL(10,7) NOT NULL,
  `lng`             DECIMAL(10,7) NOT NULL,
  `heading`         SMALLINT DEFAULT NULL,
  `recorded_at`     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_assignment` (`assignment_id`, `id`),
  KEY `idx_boy_day` (`delivery_boy_id`, `recorded_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
