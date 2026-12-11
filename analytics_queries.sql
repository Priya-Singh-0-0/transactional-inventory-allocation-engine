-- Transactional Inventory & Order Allocation Engine
-- Analytical & Operational SQL Queries (ANSI SQL / PostgreSQL)

-- ============================================================================
-- 1. Order Fulfillment Overview (INNER JOIN + LEFT JOIN)
-- ============================================================================
-- Joins orders with customer profiles, line items, and assigned warehouses.
-- LEFT JOIN on warehouses keeps unassigned PENDING orders visible.
SELECT o.order_number,
       o.status,
       CAST(o.ordered_at AS DATE)       AS order_date,
       c.full_name                      AS customer_name,
       c.tier                           AS customer_tier,
       COALESCE(w.code, 'UNASSIGNED')   AS warehouse_code,
       COALESCE(w.city, '-')            AS warehouse_city,
       SUM(oi.quantity)                 AS total_units,
       SUM(oi.quantity * oi.unit_price) AS order_total
FROM orders o
INNER JOIN customers c    ON c.customer_id = o.customer_id
INNER JOIN order_items oi ON oi.order_id = o.order_id
LEFT JOIN warehouses w    ON w.warehouse_id = o.fulfillment_warehouse_id
GROUP BY o.order_id,
         o.order_number,
         o.status,
         o.ordered_at,
         c.full_name,
         c.tier,
         w.code,
         w.city
ORDER BY o.ordered_at DESC;


-- ============================================================================
-- 2. Category Revenue & Unit Volume (GROUP BY + HAVING)
-- ============================================================================
-- Aggregates active/fulfilled sales by product category and filters to
-- categories generating at least $1,000 in revenue and 10+ units sold.
SELECT p.category,
       COUNT(DISTINCT o.order_id)                       AS order_count,
       SUM(oi.quantity)                                 AS units_sold,
       SUM(oi.quantity * oi.unit_price)                 AS gross_revenue,
       SUM(oi.quantity * (oi.unit_price - p.unit_cost)) AS gross_margin
FROM order_items oi
INNER JOIN orders o   ON o.order_id = oi.order_id
INNER JOIN products p ON p.product_id = oi.product_id
WHERE o.status IN ('ALLOCATED', 'SHIPPED', 'DELIVERED')
GROUP BY p.category
HAVING SUM(oi.quantity * oi.unit_price) >= 1000.00
   AND SUM(oi.quantity) >= 10
ORDER BY gross_revenue DESC;


-- ============================================================================
-- 3. Products Performing Above Category Average (Correlated Subquery)
-- ============================================================================
-- Identifies products whose non-cancelled revenue exceeds the average
-- per-product revenue within their own category.
WITH product_sales AS (
    SELECT p.product_id,
           p.sku,
           p.name,
           p.category,
           COALESCE(SUM(
               CASE
                   WHEN o.status <> 'CANCELLED' THEN oi.quantity * oi.unit_price
                   ELSE 0
               END
           ), 0) AS product_revenue
    FROM products p
    LEFT JOIN order_items oi ON oi.product_id = p.product_id
    LEFT JOIN orders o       ON o.order_id = oi.order_id
    GROUP BY p.product_id, p.sku, p.name, p.category
)
SELECT ps.product_id,
       ps.sku,
       ps.name,
       ps.category,
       ps.product_revenue
FROM product_sales ps
WHERE ps.product_revenue > (
    SELECT AVG(ps2.product_revenue)
    FROM product_sales ps2
    WHERE ps2.category = ps.category
)
ORDER BY ps.category, ps.product_revenue DESC;


-- ============================================================================
-- 4. Warehouses With Zero Stockouts (Non-Correlated Subquery)
-- ============================================================================
-- Lists active warehouses where every stocked SKU has positive available stock.
SELECT w.warehouse_id,
       w.code,
       w.name,
       w.city,
       w.country_code
FROM warehouses w
WHERE w.is_active = TRUE
  AND w.warehouse_id NOT IN (
      SELECT DISTINCT i.warehouse_id
      FROM inventory i
      WHERE (i.quantity_on_hand - i.quantity_reserved) <= 0
  )
ORDER BY w.warehouse_id;


-- ============================================================================
-- 5. Customer Spend Ranking & Revenue Share (CTE + RANK() Window Function)
-- ============================================================================
-- Ranks customers overall and within their membership tier by net spend.
WITH customer_spend AS (
    SELECT c.customer_id,
           c.full_name,
           c.tier,
           COUNT(DISTINCT CASE WHEN o.status <> 'CANCELLED' THEN o.order_id END) AS valid_orders,
           COALESCE(SUM(
               CASE
                   WHEN o.status <> 'CANCELLED' THEN oi.quantity * oi.unit_price
                   ELSE 0
               END
           ), 0) AS total_spend
    FROM customers c
    LEFT JOIN orders o       ON o.customer_id = c.customer_id
    LEFT JOIN order_items oi ON oi.order_id = o.order_id
    GROUP BY c.customer_id, c.full_name, c.tier
)
SELECT customer_id,
       full_name,
       tier,
       valid_orders,
       total_spend,
       RANK() OVER (ORDER BY total_spend DESC)                    AS overall_rank,
       RANK() OVER (PARTITION BY tier ORDER BY total_spend DESC)  AS tier_rank,
       ROUND(
           100.0 * total_spend / NULLIF(SUM(total_spend) OVER (), 0),
           2
       )                                                          AS revenue_share_pct
FROM customer_spend
ORDER BY overall_rank, customer_id;


-- ============================================================================
-- 6. Running Inventory Valuation per Warehouse (CTE + SUM() OVER)
-- ============================================================================
-- Computes per-SKU cost valuation and cumulative running value within each
-- warehouse, ordered from highest-value SKU to lowest.
WITH sku_valuation AS (
    SELECT w.code                             AS warehouse_code,
           p.sku,
           p.name                             AS product_name,
           i.quantity_on_hand,
           p.unit_cost,
           (i.quantity_on_hand * p.unit_cost) AS cost_valuation
    FROM inventory i
    INNER JOIN warehouses w ON w.warehouse_id = i.warehouse_id
    INNER JOIN products p   ON p.product_id = i.product_id
    WHERE i.quantity_on_hand > 0
)
SELECT warehouse_code,
       sku,
       product_name,
       quantity_on_hand,
       unit_cost,
       cost_valuation,
       SUM(cost_valuation) OVER (
           PARTITION BY warehouse_code
           ORDER BY cost_valuation DESC, sku ASC
       ) AS running_warehouse_valuation,
       SUM(cost_valuation) OVER (
           PARTITION BY warehouse_code
       ) AS total_warehouse_valuation
FROM sku_valuation
ORDER BY warehouse_code, cost_valuation DESC, sku;


-- ============================================================================
-- 7. Reusable Views: Reorder Alerts & Daily Fulfillment Summaries
-- ============================================================================
CREATE OR REPLACE VIEW vw_low_stock_reorder_alerts AS
SELECT w.code                                                 AS warehouse_code,
       p.sku,
       p.name                                                 AS product_name,
       p.category,
       i.quantity_on_hand,
       i.quantity_reserved,
       (i.quantity_on_hand - i.quantity_reserved)             AS available_qty,
       i.reorder_point,
       (i.reorder_point - (i.quantity_on_hand - i.quantity_reserved)) AS units_below_threshold
FROM inventory i
INNER JOIN warehouses w ON w.warehouse_id = i.warehouse_id
INNER JOIN products p   ON p.product_id = i.product_id
WHERE w.is_active = TRUE
  AND p.is_active = TRUE
  AND (i.quantity_on_hand - i.quantity_reserved) <= i.reorder_point
ORDER BY available_qty ASC, units_below_threshold DESC, w.code;

CREATE OR REPLACE VIEW vw_daily_fulfillment_summary AS
SELECT CAST(o.ordered_at AS DATE)                                  AS order_date,
       COALESCE(w.code, 'UNASSIGNED')                              AS warehouse_code,
       COUNT(DISTINCT o.order_id)                                  AS total_orders,
       COUNT(DISTINCT CASE WHEN o.status = 'CANCELLED' THEN o.order_id END) AS cancelled_orders,
       COALESCE(SUM(
           CASE WHEN o.status <> 'CANCELLED' THEN oi.quantity ELSE 0 END
       ), 0)                                                       AS net_units_ordered,
       COALESCE(SUM(
           CASE WHEN o.status <> 'CANCELLED' THEN oi.quantity * oi.unit_price ELSE 0 END
       ), 0)                                                       AS net_revenue
FROM orders o
LEFT JOIN warehouses w    ON w.warehouse_id = o.fulfillment_warehouse_id
LEFT JOIN order_items oi  ON oi.order_id = o.order_id
GROUP BY CAST(o.ordered_at AS DATE), COALESCE(w.code, 'UNASSIGNED')
ORDER BY order_date DESC, warehouse_code;

SELECT * FROM vw_low_stock_reorder_alerts;
SELECT * FROM vw_daily_fulfillment_summary;


-- ============================================================================
-- 8. Index Usage Verification on Order History Lookups (EXPLAIN ANALYZE)
-- ============================================================================
-- Targets composite index idx_orders_customer_ordered_at (customer_id, ordered_at DESC).
-- Note: On the small 18-row seed dataset, PostgreSQL may choose a Seq Scan
-- because all rows fit on a single heap page. At production scale (or with
-- SET enable_seqscan = off in testing), this executes an Index Scan.
EXPLAIN ANALYZE
SELECT o.order_id,
       o.order_number,
       o.status,
       o.ordered_at
FROM orders o
WHERE o.customer_id = 1
ORDER BY o.ordered_at DESC
LIMIT 10;
