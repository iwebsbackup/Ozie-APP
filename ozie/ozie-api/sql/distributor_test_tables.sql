-- Delivery boys created by distributor
CREATE TABLE IF NOT EXISTS `Distributor_test_delivery_boys` (
  `id`             INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `distributor_id` INT UNSIGNED NOT NULL,
  `name`           VARCHAR(150) NOT NULL,
  `mobile`         VARCHAR(15)  NOT NULL,
  `is_active`      TINYINT(1)   NOT NULL DEFAULT 1,
  `created_at`     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_mobile` (`mobile`),
  KEY `idx_distributor` (`distributor_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Accepted order -> delivery boy assignment (one order = one delivery boy)
CREATE TABLE IF NOT EXISTS `Distributor_test_assignments` (
  `id`              INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `order_id`        INT UNSIGNED NOT NULL,
  `delivery_boy_id` INT UNSIGNED NOT NULL,
  `distributor_id`  INT UNSIGNED NOT NULL,
  `delivery_status` ENUM('Assigned','Delivered') NOT NULL DEFAULT 'Assigned',
  `assigned_at`     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `delivered_at`    DATETIME DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_order` (`order_id`),
  KEY `idx_boy` (`delivery_boy_id`),
  KEY `idx_distributor` (`distributor_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Delivery boy login tokens
CREATE TABLE IF NOT EXISTS `Distributor_test_delivery_tokens` (
  `id`              INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `delivery_boy_id` INT UNSIGNED NOT NULL,
  `token_hash`      CHAR(64) NOT NULL,
  `expires_at`      DATETIME NOT NULL,
  `created_at`      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_token` (`token_hash`),
  KEY `idx_boy` (`delivery_boy_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
