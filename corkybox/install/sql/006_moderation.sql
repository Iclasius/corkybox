-- Corkybox, migration 6 : modération.
CREATE TABLE IF NOT EXISTS cb_suspensions (
    album_id INT UNSIGNED NOT NULL,
    reason VARCHAR(200) NOT NULL DEFAULT '',
    actor VARCHAR(80) NOT NULL,
    created_at DATETIME NOT NULL,
    PRIMARY KEY (album_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Version fautive bloquée : les autres versions restent lisibles.
CREATE TABLE IF NOT EXISTS cb_blocked_versions (
    version_id INT UNSIGNED NOT NULL,
    album_id INT UNSIGNED NOT NULL,
    created_at DATETIME NOT NULL,
    PRIMARY KEY (version_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS cb_reports (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    album_id INT UNSIGNED NOT NULL,
    reporter_id VARCHAR(80) NOT NULL,
    reason VARCHAR(200) NOT NULL,
    state ENUM('open','closed') NOT NULL DEFAULT 'open',
    created_at DATETIME NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_cb_reports (album_id, reporter_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Interdiction de publier. until_at nul : permanente.
CREATE TABLE IF NOT EXISTS cb_sanctions (
    creator_id VARCHAR(80) NOT NULL,
    until_at DATETIME NULL,
    reason VARCHAR(200) NOT NULL DEFAULT '',
    created_at DATETIME NOT NULL,
    PRIMARY KEY (creator_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS cb_banned_words (
    word VARCHAR(40) NOT NULL,
    PRIMARY KEY (word)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
