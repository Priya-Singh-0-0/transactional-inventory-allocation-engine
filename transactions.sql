-- Transactional Inventory & Order Allocation Engine
-- Atomic Order Placement, Fulfillment, Cancellation, and Rollback Workflows

-- ============================================================================
-- 1. Place & Allocate a Multi-Item Order (Happy Path -> COMMIT)
-- ============================================================================
-- Locks target inventory rows in ascending product_id order to prevent
-- deadlocks when concurrent transactions allocate overlapping SKUs.
BEGIN;

SELECT inventory_id,
       product_id,
       quantity_on_hand,
       quantity_reserved,
       (quantity_on_hand - quantity_reserved) AS available_qty
FROM inventory
WHERE warehouse_id = 1
  AND product_id IN (1, 3)
ORDER BY product_id
FOR UPDATE;

WITH new_order AS (
    INSERT INTO orders (order_number, customer_id, fulfillment_warehouse_id, status)
    VALUES ('ORD-2026-0101', 1, 1, 'ALLOCATED')
    RETURNING order_id, fulfillment_warehouse_id
),
requested_items (product_id, qty) AS (
    VALUES (1, 2),
           (3, 1)
),
inserted_items AS (
    INSERT INTO order_items (order_id, product_id, quantity, unit_price)
    SELECT no.order_id, r.product_id, r.qty, p.unit_price
    FROM new_order no
    JOIN requested_items r ON TRUE
    JOIN products p ON p.product_id = r.product_id
    RETURNING order_id, product_id, quantity
),
updated_inventory AS (
    UPDATE inventory i
    SET quantity_reserved = i.quantity_reserved + ii.quantity,
        updated_at        = NOW()
    FROM inserted_items ii
    JOIN new_order no ON no.order_id = ii.order_id
    WHERE i.warehouse_id = no.fulfillment_warehouse_id
      AND i.product_id   = ii.product_id
      AND (i.quantity_on_hand - i.quantity_reserved) >= ii.quantity
    RETURNING i.warehouse_id,
              i.product_id,
              ii.order_id,
              ii.quantity,
              i.quantity_on_hand  AS on_hand_after,
              i.quantity_reserved AS reserved_after
)
INSERT INTO stock_audit_logs (
    warehouse_id, product_id, order_id, change_type,
    quantity_delta, on_hand_after, reserved_after, reason
)
SELECT ui.warehouse_id,
       ui.product_id,
       ui.order_id,
       'RESERVE',
       -ui.quantity,
       ui.on_hand_after,
       ui.reserved_after,
       'Allocated stock for ORD-2026-0101'
FROM updated_inventory ui;

COMMIT;


-- ============================================================================
-- 2. Ship an Allocated Order & Deduct Physical Stock (COMMIT)
-- ============================================================================
-- Transitions ORD-2026-0013 from ALLOCATED -> SHIPPED and decrements both
-- quantity_on_hand and quantity_reserved atomically.
BEGIN;

SELECT order_id, fulfillment_warehouse_id, status
FROM orders
WHERE order_number = 'ORD-2026-0013'
FOR UPDATE;

SELECT i.inventory_id,
       i.product_id,
       i.quantity_on_hand,
       i.quantity_reserved
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
JOIN inventory i    ON i.warehouse_id = o.fulfillment_warehouse_id
                   AND i.product_id   = oi.product_id
WHERE o.order_number = 'ORD-2026-0013'
ORDER BY i.product_id
FOR UPDATE OF i;

WITH shipped_order AS (
    UPDATE orders
    SET status     = 'SHIPPED',
        shipped_at = NOW(),
        updated_at = NOW()
    WHERE order_number = 'ORD-2026-0013'
      AND status = 'ALLOCATED'
    RETURNING order_id, fulfillment_warehouse_id
),
deducted_inventory AS (
    UPDATE inventory i
    SET quantity_on_hand  = i.quantity_on_hand  - oi.quantity,
        quantity_reserved = i.quantity_reserved - oi.quantity,
        updated_at        = NOW()
    FROM shipped_order so
    JOIN order_items oi ON oi.order_id = so.order_id
    WHERE i.warehouse_id = so.fulfillment_warehouse_id
      AND i.product_id   = oi.product_id
    RETURNING i.warehouse_id,
              i.product_id,
              so.order_id,
              oi.quantity,
              i.quantity_on_hand  AS on_hand_after,
              i.quantity_reserved AS reserved_after
)
INSERT INTO stock_audit_logs (
    warehouse_id, product_id, order_id, change_type,
    quantity_delta, on_hand_after, reserved_after, reason
)
SELECT di.warehouse_id,
       di.product_id,
       di.order_id,
       'DEDUCT',
       -di.quantity,
       di.on_hand_after,
       di.reserved_after,
       'Physical stock deduction on shipment of ORD-2026-0013'
FROM deducted_inventory di;

COMMIT;


-- ============================================================================
-- 3. Cancel an Allocated Order & Release Reserved Stock (COMMIT)
-- ============================================================================
-- Transitions ORD-2026-0014 from ALLOCATED -> CANCELLED and returns reserved
-- units back to available inventory.
BEGIN;

SELECT order_id, fulfillment_warehouse_id, status
FROM orders
WHERE order_number = 'ORD-2026-0014'
FOR UPDATE;

SELECT i.inventory_id,
       i.product_id,
       i.quantity_on_hand,
       i.quantity_reserved
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
JOIN inventory i    ON i.warehouse_id = o.fulfillment_warehouse_id
                   AND i.product_id   = oi.product_id
WHERE o.order_number = 'ORD-2026-0014'
ORDER BY i.product_id
FOR UPDATE OF i;

WITH cancelled_order AS (
    UPDATE orders
    SET status     = 'CANCELLED',
        updated_at = NOW()
    WHERE order_number = 'ORD-2026-0014'
      AND status IN ('PENDING', 'ALLOCATED')
    RETURNING order_id, fulfillment_warehouse_id
),
released_inventory AS (
    UPDATE inventory i
    SET quantity_reserved = i.quantity_reserved - oi.quantity,
        updated_at        = NOW()
    FROM cancelled_order co
    JOIN order_items oi ON oi.order_id = co.order_id
    WHERE co.fulfillment_warehouse_id IS NOT NULL
      AND i.warehouse_id = co.fulfillment_warehouse_id
      AND i.product_id   = oi.product_id
    RETURNING i.warehouse_id,
              i.product_id,
              co.order_id,
              oi.quantity,
              i.quantity_on_hand  AS on_hand_after,
              i.quantity_reserved AS reserved_after
)
INSERT INTO stock_audit_logs (
    warehouse_id, product_id, order_id, change_type,
    quantity_delta, on_hand_after, reserved_after, reason
)
SELECT ri.warehouse_id,
       ri.product_id,
       ri.order_id,
       'RELEASE',
       ri.quantity,
       ri.on_hand_after,
       ri.reserved_after,
       'Released reserved stock on cancellation of ORD-2026-0014'
FROM released_inventory ri;

COMMIT;


-- ============================================================================
-- 4. Oversell Prevention & Explicit Rollback
-- ============================================================================
-- Simulates an order requesting 50 units of product_id = 2 at warehouse_id = 1
-- where available_qty is only 3. After acquiring the row lock and observing
-- insufficient stock, the caller aborts cleanly. (Even without the check,
-- chk_inventory_reserved_lte_on_hand blocks any oversell at the constraint layer.)
BEGIN;

SELECT inventory_id,
       warehouse_id,
       product_id,
       quantity_on_hand,
       quantity_reserved,
       (quantity_on_hand - quantity_reserved) AS available_qty
FROM inventory
WHERE warehouse_id = 1
  AND product_id = 2
FOR UPDATE;

-- Caller verifies available_qty (3) < requested_qty (50) and aborts:
ROLLBACK;
