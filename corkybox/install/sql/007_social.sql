-- Corkybox, migration 7 : favoris, avis et signalements d'avis.
CREATE TABLE IF NOT EXISTS cb_favorites (
    character_id VARCHAR(80) NOT NULL,
    album_id INT UNSIGNED NOT NULL,
    created_at DATETIME NOT NULL,
    PRIMARY KEY (character_id, album_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Un avis par acheteur et par disque, modifiable.
CREATE TABLE IF NOT EXISTS cb_reviews (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    album_id INT UNSIGNED NOT NULL,
    author_id VARCHAR(80) NOT NULL,
    author_name VARCHAR(60) NOT NULL,
    stars TINYINT UNSIGNED NOT NULL,
    comment VARCHAR(200) NOT NULL DEFAULT '',
    updated_at DATETIME NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_cb_reviews (album_id, author_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS cb_review_reports (
    review_id INT UNSIGNED NOT NULL,
    reporter_id VARCHAR(80) NOT NULL,
    PRIMARY KEY (review_id, reporter_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
