CREATE TABLE IF NOT EXISTS `qb_banking_accounts` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `holder` VARCHAR(64) NOT NULL,
    `card_number` VARCHAR(32) NOT NULL,
    `balance` BIGINT NOT NULL DEFAULT 0,
    `owner` VARCHAR(50) NOT NULL,
    `users` LONGTEXT NOT NULL,
    `frozen` TINYINT(1) NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    KEY `owner` (`owner`)
);

CREATE TABLE IF NOT EXISTS `qb_banking_transactions` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `account_id` VARCHAR(64) DEFAULT NULL,
    `identifier` VARCHAR(50) NOT NULL,
    `description` VARCHAR(255) NOT NULL,
    `type` VARCHAR(50) NOT NULL,
    `amount` INT NOT NULL,
    `is_income` TINYINT(1) NOT NULL DEFAULT 0,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `identifier` (`identifier`),
    KEY `account_id` (`account_id`),
    KEY `created_at` (`created_at`)
);

CREATE TABLE IF NOT EXISTS `qb_banking_bills` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `identifier` VARCHAR(50) NOT NULL,
    `description` VARCHAR(255) NOT NULL,
    `type` VARCHAR(50) NOT NULL,
    `amount` INT NOT NULL,
    `is_paid` TINYINT(1) NOT NULL DEFAULT 0,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `identifier` (`identifier`)
);

CREATE TABLE IF NOT EXISTS `qb_banking_society` (
    `job` VARCHAR(50) NOT NULL,
    `money` INT NOT NULL DEFAULT 0,
    PRIMARY KEY (`job`)
);
