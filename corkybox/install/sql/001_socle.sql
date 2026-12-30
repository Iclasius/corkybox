-- Corkybox, migration 1 : socle. Appliquée automatiquement au démarrage.
-- Disquaires et studios partagent la même structure : une table avec le champ `kind`.
CREATE TABLE IF NOT EXISTS cb_locations (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    kind ENUM('shop','studio') NOT NULL,
    name VARCHAR(60) NOT NULL,
    model VARCHAR(60) NOT NULL,
    scenario VARCHAR(60) NOT NULL,
    x DOUBLE NOT NULL,
    y DOUBLE NOT NULL,
    z DOUBLE NOT NULL,
    heading DOUBLE NOT NULL,
    blip TINYINT(1) NOT NULL DEFAULT 1,
    blip_sprite SMALLINT UNSIGNED NOT NULL,
    blip_color SMALLINT UNSIGNED NOT NULL,
    active TINYINT(1) NOT NULL DEFAULT 1,
    created_by VARCHAR(80) NOT NULL,
    created_at DATETIME NOT NULL,
    updated_at DATETIME NOT NULL,
    PRIMARY KEY (id),
    KEY idx_cb_locations_active (active)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS cb_audit (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    created_at DATETIME NOT NULL,
    actor VARCHAR(80) NOT NULL,
    actor_name VARCHAR(80) NOT NULL,
    action VARCHAR(60) NOT NULL,
    target VARCHAR(80) NULL,
    reason VARCHAR(255) NULL,
    details TEXT NULL,
    PRIMARY KEY (id),
    KEY idx_cb_audit_created (created_at),
    KEY idx_cb_audit_action (action)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
