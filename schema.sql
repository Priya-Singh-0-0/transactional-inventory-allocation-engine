-- Transactional Inventory & Order Allocation Engine
-- PostgreSQL / ANSI SQL Schema (3NF)

DROP VIEW IF EXISTS vw_daily_fulfillment_summary;
DROP VIEW IF EXISTS vw_low_stock_reorder_alerts;

DROP TABLE IF EXISTS stock_audit_logs CASCADE;
DROP TABLE IF EXISTS order_items CASCADE;
DROP TABLE IF EXISTS orders CASCADE;
DROP TABLE IF EXISTS inventory CASCADE;
DROP TABLE IF EXISTS customers CASCADE;
DROP TABLE IF EXISTS products CASCADE;
DROP TABLE IF EXISTS warehouses CASCADE;

CREATE TABLE warehouses (
    warehouse_id SERIAL PRIMARY KEY,
    code         VARCHAR(16)  NOT NULL UNIQUE,
    name         VARCHAR(100) NOT NULL,
    city         VARCHAR(60)  NOT NULL,
    state_region VARCHAR(60),
    country_code CHAR(2)      NOT NULL,
    is_active    BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE TABLE products (
    product_id SERIAL PRIMARY KEY,
    sku        VARCHAR(32)    NOT NULL UNIQUE,
    name       VARCHAR(150)   NOT NULL,
    category   VARCHAR(60)    NOT NULL,
    unit_price NUMERIC(10, 2) NOT NULL CHECK (unit_price > 0),
    unit_cost  NUMERIC(10, 2) NOT NULL CHECK (unit_cost >= 0),
    is_active  BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);

CREATE TABLE inventory (
    inventory_id      SERIAL PRIMARY KEY,
    warehouse_id      INT         NOT NULL REFERENCES warehouses(warehouse_id) ON DELETE RESTRICT,
    product_id        INT         NOT NULL REFERENCES products(product_id) ON DELETE RESTRICT,
    quantity_on_hand  INT         NOT NULL DEFAULT 0 CHECK (quantity_on_hand >= 0),
    quantity_reserved INT         NOT NULL DEFAULT 0 CHECK (quantity_reserved >= 0),
    reorder_point     INT         NOT NULL DEFAULT 10 CHECK (reorder_point >= 0),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_inventory_warehouse_product UNIQUE (warehouse_id, product_id),
    CONSTRAINT chk_inventory_reserved_lte_on_hand CHECK (quantity_reserved <= quantity_on_hand)
);

CREATE TABLE customers (
    customer_id  SERIAL PRIMARY KEY,
    email        VARCHAR(255) NOT NULL UNIQUE,
    full_name    VARCHAR(120) NOT NULL,
    tier         VARCHAR(20)  NOT NULL DEFAULT 'STANDARD'
                     CHECK (tier IN ('STANDARD', 'PRIME', 'WHOLESALE')),
    city         VARCHAR(60)  NOT NULL,
    country_code CHAR(2)      NOT NULL,
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE TABLE orders (
    order_id                 SERIAL PRIMARY KEY,
    order_number             VARCHAR(32) NOT NULL UNIQUE,
    customer_id              INT         NOT NULL REFERENCES customers(customer_id) ON DELETE RESTRICT,
    fulfillment_warehouse_id INT         REFERENCES warehouses(warehouse_id) ON DELETE RESTRICT,
    status                   VARCHAR(20) NOT NULL DEFAULT 'PENDING'
                                 CHECK (status IN ('PENDING', 'ALLOCATED', 'SHIPPED', 'DELIVERED', 'CANCELLED')),
    ordered_at               TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    shipped_at               TIMESTAMPTZ,
    updated_at               TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_orders_shipped_after_ordered CHECK (shipped_at IS NULL OR shipped_at >= ordered_at)
);

-- Stores unit_price at time of purchase to preserve historical accuracy if catalog pricing changes.
CREATE TABLE order_items (
    order_item_id SERIAL PRIMARY KEY,
    order_id      INT            NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    product_id    INT            NOT NULL REFERENCES products(product_id) ON DELETE RESTRICT,
    quantity      INT            NOT NULL CHECK (quantity > 0),
    unit_price    NUMERIC(10, 2) NOT NULL CHECK (unit_price > 0),
    CONSTRAINT uq_order_items_order_product UNIQUE (order_id, product_id)
);

CREATE TABLE stock_audit_logs (
    audit_id       BIGSERIAL PRIMARY KEY,
    warehouse_id   INT         NOT NULL REFERENCES warehouses(warehouse_id) ON DELETE RESTRICT,
    product_id     INT         NOT NULL REFERENCES products(product_id) ON DELETE RESTRICT,
    order_id       INT         REFERENCES orders(order_id) ON DELETE SET NULL,
    change_type    VARCHAR(20) NOT NULL
                       CHECK (change_type IN ('RESTOCK', 'RESERVE', 'RELEASE', 'DEDUCT', 'ADJUSTMENT')),
    quantity_delta INT         NOT NULL CHECK (quantity_delta <> 0),
    on_hand_after  INT         NOT NULL CHECK (on_hand_after >= 0),
    reserved_after INT         NOT NULL CHECK (reserved_after >= 0),
    reason         VARCHAR(255),
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Indexes for common lookup patterns
CREATE INDEX idx_products_category
    ON products (category);

CREATE INDEX idx_inventory_product_warehouse
    ON inventory (product_id, warehouse_id);

CREATE INDEX idx_inventory_low_stock
    ON inventory (warehouse_id, product_id)
    WHERE (quantity_on_hand - quantity_reserved) <= reorder_point;

CREATE INDEX idx_orders_customer_ordered_at
    ON orders (customer_id, ordered_at DESC);

CREATE INDEX idx_orders_status_ordered_at
    ON orders (status, ordered_at);

CREATE INDEX idx_orders_warehouse_status
    ON orders (fulfillment_warehouse_id, status)
    WHERE fulfillment_warehouse_id IS NOT NULL;

CREATE INDEX idx_order_items_product_id
    ON order_items (product_id);

CREATE INDEX idx_stock_audit_warehouse_product_created
    ON stock_audit_logs (warehouse_id, product_id, created_at DESC);

CREATE INDEX idx_stock_audit_order_id
    ON stock_audit_logs (order_id)
    WHERE order_id IS NOT NULL;
