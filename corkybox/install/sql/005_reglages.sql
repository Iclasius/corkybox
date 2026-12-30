-- Corkybox, migration 5 : réglages modifiés en jeu (ils priment sur les fichiers config).
CREATE TABLE IF NOT EXISTS cb_settings (
    name VARCHAR(40) NOT NULL,
    value INT UNSIGNED NOT NULL,
    updated_at DATETIME NOT NULL,
    PRIMARY KEY (name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
