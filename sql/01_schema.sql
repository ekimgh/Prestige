-- acore_characters: tracks how many times each character has prestiged
CREATE TABLE IF NOT EXISTS `prestige_stats` (
    `player_id` INT UNSIGNED NOT NULL,
    `prestige_level` INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`player_id`)
) ENGINE=InnoDB;
