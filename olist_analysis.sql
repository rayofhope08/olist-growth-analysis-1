-- =============================================================================
-- Olist Growth Analysis (PostgreSQL)
-- Question: where does a Brazilian e-commerce marketplace lose customers,
--           and what could increase repeat purchases?
-- Data: Brazilian E-Commerce Public Dataset by Olist (Kaggle), CC BY-NC-SA 4.0
--       ~100k orders, Sep 2016 - Oct 2018. Data files are not included here.
--
-- How to use: run the queries one at a time (highlight, then F5).
-- Definitions:
--   * A person is identified by customer_unique_id (customer_id changes per order).
--   * Revenue = item price only (no freight), on delivered orders.
-- =============================================================================


-- =============================================================================
-- 0. SETUP (run once). Import each CSV with Header ON, comma delimiter, UTF8.
-- =============================================================================

CREATE TABLE IF NOT EXISTS customers (
    customer_id              TEXT PRIMARY KEY,
    customer_unique_id       TEXT,
    customer_zip_code_prefix TEXT,
    customer_city            TEXT,
    customer_state           TEXT
);

CREATE TABLE IF NOT EXISTS orders (
    order_id                       TEXT PRIMARY KEY,
    customer_id                    TEXT,
    order_status                   TEXT,
    order_purchase_timestamp       TIMESTAMP,
    order_approved_at              TIMESTAMP,
    order_delivered_carrier_date   TIMESTAMP,
    order_delivered_customer_date  TIMESTAMP,
    order_estimated_delivery_date  TIMESTAMP
);

CREATE TABLE IF NOT EXISTS order_items (
    order_id            TEXT,
    order_item_id       INT,
    product_id          TEXT,
    seller_id           TEXT,
    shipping_limit_date TIMESTAMP,
    price               NUMERIC(10,2),
    freight_value       NUMERIC(10,2)
);

CREATE TABLE IF NOT EXISTS order_payments (
    order_id             TEXT,
    payment_sequential   INT,
    payment_type         TEXT,
    payment_installments INT,
    payment_value        NUMERIC(10,2)
);

-- Only needed for the optional category query in section 9
CREATE TABLE IF NOT EXISTS products (
    product_id                 TEXT PRIMARY KEY,
    product_category_name      TEXT,
    product_name_length        INT,
    product_description_length INT,
    product_photos_qty         INT,
    product_weight_g           INT,
    product_length_cm          INT,
    product_height_cm          INT,
    product_width_cm           INT
);

CREATE TABLE IF NOT EXISTS product_category_name_translation (
    product_category_name         TEXT,
    product_category_name_english TEXT
);


-- =============================================================================
-- 1. DATA CHECKS
-- =============================================================================

-- Row counts (expected: customers 99,441 | orders 99,441 | order_items ~112,650 | order_payments ~103,886)
SELECT COUNT(*) FROM customers;
SELECT COUNT(*) FROM orders;
SELECT COUNT(*) FROM order_items;
SELECT COUNT(*) FROM order_payments;

-- Header-row check: if the CSV was imported with Header OFF, the column names
-- load as a fake customer and the count is 99,442. This should return 0 rows.
SELECT * FROM customers WHERE customer_id = 'customer_id';
-- If it returns a row, remove it:
-- DELETE FROM customers WHERE customer_id = 'customer_id';

-- Orders per status
SELECT order_status, COUNT(*) AS orders
FROM orders
GROUP BY order_status
ORDER BY orders DESC;

-- Period covered by the data
SELECT MIN(order_purchase_timestamp) AS first_order,
       MAX(order_purchase_timestamp) AS last_order
FROM orders;

-- Orders (customer rows) vs. real people
SELECT COUNT(*) AS customer_rows,
       COUNT(DISTINCT customer_unique_id) AS real_customers
FROM customers;

-- Missing dates (COUNT(column) ignores NULLs, so a lower number = never reached that stage)
SELECT COUNT(*) AS total,
       COUNT(order_approved_at) AS approved,
       COUNT(order_delivered_customer_date) AS delivered_date
FROM orders;


-- =============================================================================
-- 2. ORDER FUNNEL: created -> approved -> shipped -> delivered
-- =============================================================================

SELECT COUNT(*) AS created,
       COUNT(order_approved_at) AS approved,
       COUNT(order_delivered_carrier_date) AS shipped,
       COUNT(order_delivered_customer_date) AS delivered,
       ROUND(100.0 * COUNT(order_delivered_customer_date) / COUNT(*), 1) AS pct_delivered
FROM orders;


-- =============================================================================
-- 3. REPEAT PURCHASE RATE
-- Share of customers (unique people) with more than one order, any order status.
-- =============================================================================

WITH cust AS (
    SELECT c.customer_unique_id,
           COUNT(DISTINCT o.order_id) AS orders
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    GROUP BY 1
)
SELECT COUNT(*) AS customers,
       COUNT(*) FILTER (WHERE orders > 1) AS repeat_customers,
       ROUND(100.0 * COUNT(*) FILTER (WHERE orders > 1) / COUNT(*), 2) AS repeat_rate_pct
FROM cust;


-- =============================================================================
-- 4. MONTHLY ORDERS AND REVENUE (delivered orders, item price only)
-- 2016 is sparse; read trends from January 2017 onward.
-- =============================================================================

SELECT DATE_TRUNC('month', o.order_purchase_timestamp)::date AS month,
       COUNT(DISTINCT o.order_id) AS orders,
       ROUND(SUM(oi.price), 2) AS revenue
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY 1
ORDER BY 1;


-- =============================================================================
-- 5. TOP 5 STATES BY ORDER VOLUME
-- =============================================================================

SELECT c.customer_state,
       COUNT(o.order_id) AS total_orders
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_state
ORDER BY total_orders DESC
LIMIT 5;


-- =============================================================================
-- 6. COHORT RETENTION
-- Cohort = month of a customer's first delivered order.
-- month_number = months since that first order (0 = the first order itself).
-- Small early cohorts and cut-short recent cohorts are noisy: read with care.
-- =============================================================================

WITH customer_orders AS (
    SELECT c.customer_unique_id,
           DATE_TRUNC('month', o.order_purchase_timestamp)::date AS order_month,
           DATE_TRUNC('month', MIN(o.order_purchase_timestamp)
               OVER (PARTITION BY c.customer_unique_id))::date AS cohort_month
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
),
cohort_activity AS (
    SELECT cohort_month,
           order_month,
           ((EXTRACT(YEAR FROM order_month) - EXTRACT(YEAR FROM cohort_month)) * 12
            + (EXTRACT(MONTH FROM order_month) - EXTRACT(MONTH FROM cohort_month)))::int AS month_number,
           COUNT(DISTINCT customer_unique_id) AS active_customers
    FROM customer_orders
    GROUP BY 1, 2, 3
)
SELECT cohort_month,
       month_number,
       active_customers,
       FIRST_VALUE(active_customers) OVER (PARTITION BY cohort_month ORDER BY month_number) AS cohort_size,
       ROUND(100.0 * active_customers
             / FIRST_VALUE(active_customers) OVER (PARTITION BY cohort_month ORDER BY month_number), 2) AS retention_pct
FROM cohort_activity
ORDER BY cohort_month, month_number;


-- =============================================================================
-- 7. LATE FIRST DELIVERY vs. REPEAT RATE
-- First order = first DELIVERED order; repeater = more than one DELIVERED order.
-- Observational comparison: shows a link, not a cause.
-- =============================================================================

WITH delivered AS (
    SELECT c.customer_unique_id,
           o.order_delivered_customer_date,
           o.order_estimated_delivery_date,
           ROW_NUMBER() OVER (PARTITION BY c.customer_unique_id
                              ORDER BY o.order_purchase_timestamp) AS order_rank,
           COUNT(*) OVER (PARTITION BY c.customer_unique_id) AS total_orders
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_estimated_delivery_date IS NOT NULL
),
first_orders AS (
    SELECT *,
           (order_delivered_customer_date > order_estimated_delivery_date) AS is_late
    FROM delivered
    WHERE order_rank = 1
)
SELECT is_late,
       COUNT(*) AS customers,
       COUNT(*) FILTER (WHERE total_orders > 1) AS repeaters,
       ROUND(100.0 * COUNT(*) FILTER (WHERE total_orders > 1) / COUNT(*), 2) AS repeat_pct
FROM first_orders
GROUP BY is_late;


-- =============================================================================
-- 8. (OPTIONAL) TOP 5 PRODUCT CATEGORIES BY REVENUE
-- Needs the products and product_category_name_translation tables loaded
-- (see section 0). Delivered orders, item price only.
-- =============================================================================

SELECT COALESCE(t.product_category_name_english, p.product_category_name, 'unknown') AS category,
       COUNT(DISTINCT oi.order_id) AS delivered_orders,
       ROUND(SUM(oi.price), 2) AS item_revenue
FROM order_items oi
JOIN orders o ON oi.order_id = o.order_id
LEFT JOIN products p ON oi.product_id = p.product_id
LEFT JOIN product_category_name_translation t
       ON p.product_category_name = t.product_category_name
WHERE o.order_status = 'delivered'
GROUP BY 1
ORDER BY item_revenue DESC
LIMIT 5;
