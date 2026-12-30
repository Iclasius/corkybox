-- Corkybox, migration 3 : registre des baladeurs et des CD (un numéro de série chacun).
CREATE TABLE IF NOT EXISTS cb_players (
    serial VARCHAR(32) NOT NULL,
    state ENUM('active','destroyed') NOT NULL DEFAULT 'active',
    created_at DATETIME NOT NULL,
    PRIMARY KEY (serial)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- player_serial unique : un baladeur ne contient jamais deux CD.
-- creator_gift_album unique : un seul exemplaire offert par disque.
CREATE TABLE IF NOT EXISTS cb_cd_instances (
    serial VARCHAR(32) NOT NULL,
    album_id INT UNSIGNED NOT NULL,
    version_id INT UNSIGNED NOT NULL,
    state ENUM('inventory','inserted','destroyed') NOT NULL DEFAULT 'inventory',
    player_serial VARCHAR(32) NULL,
    origin ENUM('creator','sale','staff') NOT NULL,
    creator_gift_album INT UNSIGNED NULL,
    created_at DATETIME NOT NULL,
    updated_at DATETIME NOT NULL,
    PRIMARY KEY (serial),
    UNIQUE KEY uq_cb_cd_player (player_serial),
    UNIQUE KEY uq_cb_cd_gift (creator_gift_album),
    CONSTRAINT fk_cb_cd_version FOREIGN KEY (version_id) REFERENCES cb_album_versions (id),
    CONSTRAINT fk_cb_cd_album FOREIGN KEY (album_id) REFERENCES cb_albums (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
