-- Corkybox, migration 8 : frais réellement payés par les créateurs (calcul du bénéfice).
CREATE TABLE IF NOT EXISTS cb_costs (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    creator_id VARCHAR(80) NOT NULL,
    album_id INT UNSIGNED NOT NULL,
    kind ENUM('creation','restock') NOT NULL,
    amount INT UNSIGNED NOT NULL,
    created_at DATETIME NOT NULL,
    PRIMARY KEY (id),
    KEY idx_cb_costs_creator (creator_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
