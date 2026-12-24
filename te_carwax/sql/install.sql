-- Wax and sealant per plate. Shared with te_mechanic (server/vehicle/protection.lua), which reads and
-- writes the same rows; runs at every start, so only repeatable statements.
CREATE TABLE IF NOT EXISTS `te_vehicle_protection` (
    `plate`      VARCHAR(16) NOT NULL,
    `data`       LONGTEXT    NULL DEFAULT NULL,
    `updated_at` TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`plate`)
);
