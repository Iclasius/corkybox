-- Corkybox, migration 2 : albums, versions immuables, pistes et offres.
CREATE TABLE IF NOT EXISTS cb_albums (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    creator_id VARCHAR(80) NOT NULL,
    current_version_id INT UNSIGNED NULL,
    max_tracks_paid SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    created_at DATETIME NOT NULL,
    updated_at DATETIME NOT NULL,
    PRIMARY KEY (id),
    KEY idx_cb_albums_creator (creator_id),
    KEY idx_cb_albums_version (current_version_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS cb_album_versions (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    album_id INT UNSIGNED NOT NULL,
    version_number INT UNSIGNED NOT NULL,
    title VARCHAR(80) NOT NULL,
    artist VARCHAR(60) NOT NULL,
    label VARCHAR(60) NOT NULL,
    description VARCHAR(500) NOT NULL,
    other_info VARCHAR(500) NOT NULL,
    year SMALLINT UNSIGNED NOT NULL,
    genre VARCHAR(40) NOT NULL,
    explicit TINYINT(1) NOT NULL,
    type ENUM('single','ep','album') NOT NULL,
    track_count SMALLINT UNSIGNED NOT NULL,
    cover VARCHAR(500) NOT NULL,
    created_at DATETIME NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_cb_versions (album_id, version_number),
    CONSTRAINT fk_cb_versions_album FOREIGN KEY (album_id) REFERENCES cb_albums (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS cb_tracks (
    version_id INT UNSIGNED NOT NULL,
    position SMALLINT UNSIGNED NOT NULL,
    title VARCHAR(80) NOT NULL,
    duration SMALLINT UNSIGNED NULL,
    source_type ENUM('url','library') NOT NULL,
    source_ref VARCHAR(500) NOT NULL,
    PRIMARY KEY (version_id, position),
    CONSTRAINT fk_cb_tracks_version FOREIGN KEY (version_id) REFERENCES cb_album_versions (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS cb_offers (
    shop_id INT UNSIGNED NOT NULL,
    album_id INT UNSIGNED NOT NULL,
    visible TINYINT(1) NOT NULL DEFAULT 1,
    stock_mode ENUM('unlimited','limited') NOT NULL,
    quantity INT UNSIGNED NOT NULL DEFAULT 0,
    created_at DATETIME NOT NULL,
    updated_at DATETIME NOT NULL,
    PRIMARY KEY (shop_id, album_id),
    KEY idx_cb_offers_album (album_id),
    CONSTRAINT fk_cb_offers_shop FOREIGN KEY (shop_id) REFERENCES cb_locations (id),
    CONSTRAINT fk_cb_offers_album FOREIGN KEY (album_id) REFERENCES cb_albums (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
