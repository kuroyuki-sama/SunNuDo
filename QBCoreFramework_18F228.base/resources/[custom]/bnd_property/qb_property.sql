CREATE TABLE IF NOT EXISTS `bnd_property_ownership` (
  `property_id` varchar(64) NOT NULL,
  `citizenid` varchar(64) NOT NULL,
  `keyholders` longtext NOT NULL,
  `furniture` longtext NOT NULL,
  `locked` tinyint(1) NOT NULL DEFAULT 1,
  `allowed` longtext NOT NULL,
  `purchased_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`property_id`),
  UNIQUE KEY `uq_bnd_property_citizen` (`citizenid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
