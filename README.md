# Transactional Inventory & Order Allocation Engine

A PostgreSQL / ANSI SQL backend data model and transaction suite for multi-warehouse e-commerce inventory allocation, order fulfillment, and audit logging.

## Repository Structure

- [`schema.sql`](schema.sql) — 3NF relational schema, `CHECK` and `UNIQUE` constraints, and targeted B-tree/partial indexes.
- [`seed.sql`](seed.sql) — Sample dataset with 4 warehouses, 12 products across 4 categories, 8 customers, 18 orders (delivered, shipped, allocated, pending, cancelled), and audit logs.
- [`transactions.sql`](transactions.sql) — Atomic order placement, shipment deduction, cancellation release, and rollback workflows using `SELECT ... FOR UPDATE`.
- [`analytics_queries.sql`](analytics_queries.sql) — 8 analytical and operational queries covering joins, aggregations, subqueries, CTEs, window functions, views, and `EXPLAIN ANALYZE`.

## Schema Design & Normalization (3NF)

The schema separates core entities (`warehouses`, `products`, `customers`) from transactional and stock-tracking tables (`inventory`, `orders`, `order_items`, `stock_audit_logs`):

```
warehouses ──< inventory >── products
     │                          │
     │                          ▼
     └──< orders ──< order_items
            ▲
            │
        customers

(stock_audit_logs tracks warehouse_id, product_id, and optional order_id)
```

Key design decisions:
- **No derived order totals on `orders`**: Order totals are computed from `order_items` (`quantity * unit_price`) rather than persisted on `orders`, avoiding update anomalies and keeping the table in 3NF.
- **Historical price snapshot in `order_items`**: `order_items.unit_price` records the sale price at checkout time so subsequent catalog price updates in `products` do not alter historical order revenue.
- **Nullable `fulfillment_warehouse_id`**: Newly submitted `PENDING` orders start unassigned (`NULL`) until allocated to a specific warehouse.
- **Two-bucket stock tracking**: `inventory` tracks `quantity_on_hand` (physical units) and `quantity_reserved` (units held for `ALLOCATED` orders), enforcing `quantity_reserved <= quantity_on_hand` at the table level. Available-to-promise stock is `quantity_on_hand - quantity_reserved`.

## Concurrency & Locking Strategy

Multi-item e-commerce checkout is vulnerable to two classic concurrency bugs: **overselling** (lost updates under concurrent reads) and **deadlocks** (two transactions locking overlapping SKUs in opposite orders).

[`transactions.sql`](transactions.sql) addresses both:
1. **Pessimistic Row Locking (`SELECT ... FOR UPDATE`)**: Before reserving or deducting inventory, the transaction locks the target `inventory` rows so concurrent transactions wait until the active transaction commits or rolls back.
2. **Deterministic Lock Ordering (`ORDER BY product_id`)**: Multi-item orders lock `inventory` rows in ascending `product_id` order. Because every transaction acquires locks in the same global order, circular wait conditions (deadlocks) are avoided.
3. **Database-Level Invariant Checks**: `CHECK (quantity_reserved <= quantity_on_hand)` and `CHECK (quantity_on_hand >= 0)` guarantee that even a buggy caller cannot commit negative available stock.
4. **Immutable Audit Trail**: Every stock mutation (`RESERVE`, `DEDUCT`, `RELEASE`, `RESTOCK`, `ADJUSTMENT`) appends a row to `stock_audit_logs` within the same transaction, capturing both `on_hand_after` and `reserved_after`.

## Indexing Rationale

Beyond implicit B-tree indexes created by `PRIMARY KEY` and `UNIQUE` constraints, [`schema.sql`](schema.sql) adds targeted indexes for the main read/write paths:
- `idx_inventory_product_warehouse (product_id, warehouse_id)`: Supports cross-warehouse stock lookups for a single SKU (complementing the unique index on `(warehouse_id, product_id)`).
- `idx_inventory_low_stock (warehouse_id, product_id) WHERE (quantity_on_hand - quantity_reserved) <= reorder_point`: Partial index keeping reorder alert scans tiny.
- `idx_orders_customer_ordered_at (customer_id, ordered_at DESC)`: Covers customer order history queries without an extra sort step.
- `idx_orders_status_ordered_at (status, ordered_at)`: Speeds up worker queues polling `PENDING` and `ALLOCATED` orders.
- `idx_stock_audit_warehouse_product_created (warehouse_id, product_id, created_at DESC)`: Optimizes SKU-level audit log inspection per warehouse.

## Running Locally

### Option 1: Local PostgreSQL (`psql`)

```bash
createdb inventory_engine
psql -d inventory_engine -v ON_ERROR_STOP=1 -f schema.sql
psql -d inventory_engine -v ON_ERROR_STOP=1 -f seed.sql
psql -d inventory_engine -v ON_ERROR_STOP=1 -f transactions.sql
psql -d inventory_engine -v ON_ERROR_STOP=1 -f analytics_queries.sql
```

### Option 2: Docker

Start an ephemeral PostgreSQL 16 container and run the scripts against it:

```bash
docker run --name inventory-pg \
  -e POSTGRES_USER=postgres \
  -e POSTGRES_PASSWORD=postgres \
  -e POSTGRES_DB=inventory_engine \
  -p 5432:5432 -d postgres:16

# Wait a couple of seconds for Postgres to accept connections, then execute:
PGPASSWORD=postgres psql -h localhost -U postgres -d inventory_engine -v ON_ERROR_STOP=1 -f schema.sql
PGPASSWORD=postgres psql -h localhost -U postgres -d inventory_engine -v ON_ERROR_STOP=1 -f seed.sql
PGPASSWORD=postgres psql -h localhost -U postgres -d inventory_engine -v ON_ERROR_STOP=1 -f transactions.sql
PGPASSWORD=postgres psql -h localhost -U postgres -d inventory_engine -v ON_ERROR_STOP=1 -f analytics_queries.sql
```

To clean up the container afterward:

```bash
docker rm -f inventory-pg
```
