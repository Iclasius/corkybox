-- Corkybox, migration 4 : commandes, recettes et retraits.
-- request_id unique par acheteur : un clic répété ne paie jamais deux fois.
CREATE TABLE IF NOT EXISTS cb_orders (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    request_id VARCHAR(40) NOT NULL,
    buyer_id VARCHAR(80) NOT NULL,
    shop_id INT UNSIGNED NOT NULL,
    account ENUM('cash','bank') NOT NULL,
    total INT UNSIGNED NOT NULL,
    state ENUM('pending','delivered','cancelled','refunded','review') NOT NULL DEFAULT 'pending',
    created_at DATETIME NOT NULL,
    updated_at DATETIME NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_cb_orders_request (buyer_id, request_id),
    KEY idx_cb_orders_state (state)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- album_id vaut 0 pour un baladeur. serials : numéros remis, pour un remboursement vérifiable.
CREATE TABLE IF NOT EXISTS cb_order_lines (
    order_id INT UNSIGNED NOT NULL,
    album_id INT UNSIGNED NOT NULL,
    creator_id VARCHAR(80) NOT NULL,
    title VARCHAR(80) NOT NULL,
    quantity SMALLINT UNSIGNED NOT NULL,
    unit_price INT UNSIGNED NOT NULL,
    revenue INT UNSIGNED NOT NULL,
    serials VARCHAR(1000) NOT NULL DEFAULT '',
    PRIMARY KEY (order_id, album_id),
    KEY idx_cb_lines_creator (creator_id),
    CONSTRAINT fk_cb_lines_order FOREIGN KEY (order_id) REFERENCES cb_orders (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Recettes par créateur ET disquaire. frozen : gel par le staff.
CREATE TABLE IF NOT EXISTS cb_balances (
    creator_id VARCHAR(80) NOT NULL,
    shop_id INT UNSIGNED NOT NULL,
    available INT UNSIGNED NOT NULL DEFAULT 0,
    total_earned INT UNSIGNED NOT NULL DEFAULT 0,
    frozen TINYINT(1) NOT NULL DEFAULT 0,
    updated_at DATETIME NOT NULL,
    PRIMARY KEY (creator_id, shop_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS cb_withdrawals (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    creator_id VARCHAR(80) NOT NULL,
    shop_id INT UNSIGNED NOT NULL,
    account ENUM('cash','bank') NOT NULL,
    amount INT UNSIGNED NOT NULL,
    state ENUM('pending','paid','cancelled','review') NOT NULL DEFAULT 'pending',
    created_at DATETIME NOT NULL,
    PRIMARY KEY (id),
    KEY idx_cb_withdrawals_creator (creator_id, shop_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
