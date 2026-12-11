-- Transactional Inventory & Order Allocation Engine
-- Sample Seed Data

BEGIN;

INSERT INTO warehouses (warehouse_id, code, name, city, state_region, country_code) VALUES
    (1, 'US-EAST-1',  'Newark Fulfillment Center',      'Newark',    'NJ', 'US'),
    (2, 'US-WEST-2',  'Reno Logistics Hub',             'Reno',      'NV', 'US'),
    (3, 'EU-CENT-1',  'Frankfurt Distribution Center',  'Frankfurt', 'HE', 'DE'),
    (4, 'AP-SOUTH-1', 'Singapore Maritime Hub',         'Singapore', NULL, 'SG');

INSERT INTO products (product_id, sku, name, category, unit_price, unit_cost) VALUES
    (1,  'EL-1001', 'Wireless Mechanical Keyboard',   'Electronics', 119.99,  62.00),
    (2,  'EL-1002', '27-inch 4K IPS Monitor',         'Electronics', 349.00, 215.00),
    (3,  'EL-1003', 'USB-C GaN 100W Charger',         'Electronics',  49.50,  21.00),
    (4,  'AC-2001', 'Ergonomic Vertical Mouse',       'Accessories',  59.99,  26.50),
    (5,  'AC-2002', 'Braided Thunderbolt 4 Cable',    'Accessories',  34.00,  11.00),
    (6,  'AC-2003', 'Aluminum Laptop Stand',          'Accessories',  44.99,  17.50),
    (7,  'NW-3001', 'Wi-Fi 6E Tri-Band Router',       'Networking',  189.00,  98.00),
    (8,  'NW-3002', '8-Port 2.5GbE Managed Switch',   'Networking',  129.99,  68.00),
    (9,  'NW-3003', 'Cat6a Shielded Patch Cable 10ft','Networking',   18.50,   5.20),
    (10, 'AU-4001', 'Studio Reference Headphones',    'Audio',       169.00,  84.00),
    (11, 'AU-4002', 'USB Condenser Microphone',       'Audio',        94.00,  42.00),
    (12, 'AU-4003', 'Compact Desktop DAC/Amp',        'Audio',       139.00,  66.00);

INSERT INTO customers (customer_id, email, full_name, tier, city, country_code) VALUES
    (1, 'maya.patel@example.com',    'Maya Patel',    'PRIME',     'Boston',    'US'),
    (2, 'liam.oconnor@example.com',  'Liam O''Connor','STANDARD',  'Seattle',   'US'),
    (3, 'sofia.meyer@example.com',   'Sofia Meyer',   'WHOLESALE', 'Munich',    'DE'),
    (4, 'kenji.tanaka@example.com',  'Kenji Tanaka',  'PRIME',     'Singapore', 'SG'),
    (5, 'elena.rostova@example.com', 'Elena Rostova', 'STANDARD',  'Austin',    'US'),
    (6, 'noah.bouchard@example.com', 'Noah Bouchard', 'PRIME',     'Toronto',   'CA'),
    (7, 'priya.nair@example.com',    'Priya Nair',    'WHOLESALE', 'Bangalore', 'IN'),
    (8, 'daniel.kim@example.com',    'Daniel Kim',    'STANDARD',  'San Jose',  'US');

-- Note: quantity_reserved matches the exact sum of ALLOCATED order_items per (warehouse_id, product_id).
-- US-EAST-1 (1) and EU-CENT-1 (3) carry zero stockouts; US-WEST-2 (2) and AP-SOUTH-1 (4) include stockout/low-stock edge cases.
INSERT INTO inventory (warehouse_id, product_id, quantity_on_hand, quantity_reserved, reorder_point) VALUES
    -- US-EAST-1 (wh 1): reserved -> prod 1 (2), prod 2 (1)
    (1,  1, 45, 2, 12),
    (1,  2,  4, 1,  8),  -- low stock: 3 available <= 8
    (1,  3, 60, 0, 15),
    (1,  4, 32, 0, 10),
    (1,  5, 85, 0, 20),
    (1,  6, 28, 0, 10),
    (1,  7, 19, 0,  8),
    (1,  8, 22, 0,  8),
    (1,  9, 95, 0, 25),
    (1, 10, 24, 0, 10),
    (1, 11,  6, 0, 10),  -- low stock: 6 available <= 10
    (1, 12, 14, 0,  6),

    -- US-WEST-2 (wh 2): reserved -> prod 7 (2), prod 11 (2)
    (2,  1, 30, 0, 12),
    (2,  2, 16, 0,  8),
    (2,  3, 42, 0, 15),
    (2,  4, 25, 0, 10),
    (2,  5, 50, 0, 20),
    (2,  6, 18, 0, 10),
    (2,  7,  5, 2,  8),  -- low stock: 3 available <= 8
    (2,  8, 15, 0,  8),
    (2,  9, 70, 0, 25),
    (2, 10, 12, 0, 10),
    (2, 11, 20, 2, 10),
    (2, 12,  0, 0,  6),  -- stockout

    -- EU-CENT-1 (wh 3): reserved -> prod 3 (4), prod 4 (3), prod 12 (1)
    (3,  1, 38, 0, 12),
    (3,  2, 22, 0,  8),
    (3,  3, 55, 4, 15),
    (3,  4, 27, 3, 10),
    (3,  5, 64, 0, 20),
    (3,  6, 31, 0, 10),
    (3,  7, 17, 0,  8),
    (3,  8, 26, 0,  8),
    (3,  9, 80, 0, 25),
    (3, 10, 19, 0, 10),
    (3, 11, 23, 0, 10),
    (3, 12,  4, 1,  6),  -- low stock: 3 available <= 6

    -- AP-SOUTH-1 (wh 4): reserved -> prod 2 (3), prod 8 (2)
    (4,  1, 40, 0, 12),
    (4,  2, 18, 3,  8),
    (4,  3, 48, 0, 15),
    (4,  4,  0, 0, 10),  -- stockout
    (4,  5, 72, 0, 20),
    (4,  6, 21, 0, 10),
    (4,  7, 14, 0,  8),
    (4,  8,  2, 2,  8),  -- fully reserved stockout: 0 available <= 8
    (4,  9, 65, 0, 25),
    (4, 10, 29, 0, 10),
    (4, 11, 16, 0, 10),
    (4, 12, 11, 0,  6);

INSERT INTO orders (order_id, order_number, customer_id, fulfillment_warehouse_id, status, ordered_at, shipped_at) VALUES
    (1,  'ORD-2026-0001', 1, 1,    'DELIVERED', NOW() - INTERVAL '42 days', NOW() - INTERVAL '41 days'),
    (2,  'ORD-2026-0002', 3, 3,    'DELIVERED', NOW() - INTERVAL '38 days', NOW() - INTERVAL '36 days'),
    (3,  'ORD-2026-0003', 2, 2,    'DELIVERED', NOW() - INTERVAL '31 days', NOW() - INTERVAL '30 days'),
    (4,  'ORD-2026-0004', 4, 4,    'DELIVERED', NOW() - INTERVAL '26 days', NOW() - INTERVAL '25 days'),
    (5,  'ORD-2026-0005', 5, 1,    'DELIVERED', NOW() - INTERVAL '21 days', NOW() - INTERVAL '20 days'),
    (6,  'ORD-2026-0006', 6, 1,    'DELIVERED', NOW() - INTERVAL '18 days', NOW() - INTERVAL '17 days'),
    (7,  'ORD-2026-0007', 7, 4,    'DELIVERED', NOW() - INTERVAL '15 days', NOW() - INTERVAL '14 days'),
    (8,  'ORD-2026-0008', 8, 2,    'DELIVERED', NOW() - INTERVAL '12 days', NOW() - INTERVAL '11 days'),
    (9,  'ORD-2026-0009', 3, 3,    'CANCELLED', NOW() - INTERVAL '10 days', NULL),
    (10, 'ORD-2026-0010', 1, 1,    'SHIPPED',   NOW() - INTERVAL '5 days',  NOW() - INTERVAL '4 days'),
    (11, 'ORD-2026-0011', 4, 4,    'SHIPPED',   NOW() - INTERVAL '4 days',  NOW() - INTERVAL '3 days'),
    (12, 'ORD-2026-0012', 2, 2,    'SHIPPED',   NOW() - INTERVAL '3 days',  NOW() - INTERVAL '2 days'),
    (13, 'ORD-2026-0013', 5, 1,    'ALLOCATED', NOW() - INTERVAL '2 days',  NULL),
    (14, 'ORD-2026-0014', 6, 2,    'ALLOCATED', NOW() - INTERVAL '1 day',   NULL),
    (15, 'ORD-2026-0015', 3, 3,    'ALLOCATED', NOW() - INTERVAL '1 day',   NULL),
    (16, 'ORD-2026-0016', 7, 4,    'ALLOCATED', NOW() - INTERVAL '12 hours',NULL),
    (17, 'ORD-2026-0017', 8, NULL, 'PENDING',   NOW() - INTERVAL '4 hours', NULL),
    (18, 'ORD-2026-0018', 1, NULL, 'PENDING',   NOW() - INTERVAL '1 hour',  NULL);

INSERT INTO order_items (order_id, product_id, quantity, unit_price) VALUES
    -- Order 1 (DELIVERED, wh 1)
    (1,  1, 2, 119.99),
    (1,  4, 1,  59.99),
    -- Order 2 (DELIVERED, wh 3)
    (2,  2, 4, 349.00),
    (2,  5, 6,  34.00),
    (2,  8, 2, 129.99),
    -- Order 3 (DELIVERED, wh 2)
    (3, 10, 1, 169.00),
    (3, 11, 1,  94.00),
    -- Order 4 (DELIVERED, wh 4)
    (4,  7, 2, 189.00),
    (4,  9, 5,  18.50),
    -- Order 5 (DELIVERED, wh 1)
    (5,  3, 3,  49.50),
    (5,  6, 2,  44.99),
    -- Order 6 (DELIVERED, wh 1)
    (6,  2, 1, 349.00),
    (6, 12, 1, 139.00),
    (6,  5, 2,  34.00),
    -- Order 7 (DELIVERED, wh 4)
    (7,  1, 5, 119.99),
    (7,  3, 5,  49.50),
    (7, 10, 3, 169.00),
    -- Order 8 (DELIVERED, wh 2)
    (8,  8, 1, 129.99),
    (8,  9, 4,  18.50),
    -- Order 9 (CANCELLED, wh 3)
    (9,  7, 3, 189.00),
    (9,  8, 2, 129.99),
    -- Order 10 (SHIPPED, wh 1)
    (10, 10, 2, 169.00),
    (10, 12, 1, 139.00),
    -- Order 11 (SHIPPED, wh 4)
    (11,  2, 2, 349.00),
    (11,  6, 2,  44.99),
    -- Order 12 (SHIPPED, wh 2)
    (12,  1, 1, 119.99),
    (12,  4, 2,  59.99),
    (12,  5, 1,  34.00),
    -- Order 13 (ALLOCATED, wh 1)
    (13,  1, 2, 119.99),
    (13,  2, 1, 349.00),
    -- Order 14 (ALLOCATED, wh 2)
    (14,  7, 2, 189.00),
    (14, 11, 2,  94.00),
    -- Order 15 (ALLOCATED, wh 3)
    (15,  3, 4,  49.50),
    (15,  4, 3,  59.99),
    (15, 12, 1, 139.00),
    -- Order 16 (ALLOCATED, wh 4)
    (16,  2, 3, 349.00),
    (16,  8, 2, 129.99),
    -- Order 17 (PENDING, unassigned)
    (17,  1, 1, 119.99),
    (17, 10, 1, 169.00),
    -- Order 18 (PENDING, unassigned)
    (18,  3, 2,  49.50),
    (18,  6, 1,  44.99);

-- Representative audit trail covering restocks, reservations, releases, and deductions
INSERT INTO stock_audit_logs
    (warehouse_id, product_id, order_id, change_type, quantity_delta, on_hand_after, reserved_after, reason, created_at)
VALUES
    (1,  1, NULL, 'RESTOCK',  47, 47, 0, 'Q1 opening inventory receipt',        NOW() - INTERVAL '45 days'),
    (1,  1,  1,   'RESERVE',  -2, 47, 2, 'Allocated for ORD-2026-0001',           NOW() - INTERVAL '42 days'),
    (1,  1,  1,   'DEDUCT',   -2, 45, 0, 'Shipped ORD-2026-0001',                 NOW() - INTERVAL '41 days'),
    (3,  7,  9,   'RESERVE',  -3, 17, 3, 'Allocated for ORD-2026-0009',           NOW() - INTERVAL '10 days'),
    (3,  7,  9,   'RELEASE',   3, 17, 0, 'Released on cancellation ORD-2026-0009',NOW() - INTERVAL '9 days'),
    (1,  1, 13,   'RESERVE',  -2, 45, 2, 'Allocated for ORD-2026-0013',           NOW() - INTERVAL '2 days'),
    (1,  2, 13,   'RESERVE',  -1,  4, 1, 'Allocated for ORD-2026-0013',           NOW() - INTERVAL '2 days'),
    (2,  7, 14,   'RESERVE',  -2,  5, 2, 'Allocated for ORD-2026-0014',           NOW() - INTERVAL '1 day'),
    (2, 11, 14,   'RESERVE',  -2, 20, 2, 'Allocated for ORD-2026-0014',           NOW() - INTERVAL '1 day'),
    (3,  3, 15,   'RESERVE',  -4, 55, 4, 'Allocated for ORD-2026-0015',           NOW() - INTERVAL '1 day'),
    (3,  4, 15,   'RESERVE',  -3, 27, 3, 'Allocated for ORD-2026-0015',           NOW() - INTERVAL '1 day'),
    (3, 12, 15,   'RESERVE',  -1,  4, 1, 'Allocated for ORD-2026-0015',           NOW() - INTERVAL '1 day'),
    (4,  2, 16,   'RESERVE',  -3, 18, 3, 'Allocated for ORD-2026-0016',           NOW() - INTERVAL '12 hours'),
    (4,  8, 16,   'RESERVE',  -2,  2, 2, 'Allocated for ORD-2026-0016',           NOW() - INTERVAL '12 hours');

-- Keep serial sequences aligned after explicit ID inserts
SELECT setval(pg_get_serial_sequence('warehouses', 'warehouse_id'), COALESCE(MAX(warehouse_id), 1)) FROM warehouses;
SELECT setval(pg_get_serial_sequence('products',   'product_id'),   COALESCE(MAX(product_id),   1)) FROM products;
SELECT setval(pg_get_serial_sequence('customers',  'customer_id'),  COALESCE(MAX(customer_id),  1)) FROM customers;
SELECT setval(pg_get_serial_sequence('orders',     'order_id'),     COALESCE(MAX(order_id),     1)) FROM orders;

COMMIT;
