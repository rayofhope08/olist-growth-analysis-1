CREATE TABLE customers (
    customer_id              TEXT PRIMARY KEY,
    customer_unique_id       TEXT,
    customer_zip_code_prefix TEXT,
    customer_city            TEXT,
    customer_state           TEXT
);

CREATE TABLE orders (
    order_id                       TEXT PRIMARY KEY,
    customer_id                    TEXT,
    order_status                   TEXT,
    order_purchase_timestamp       TIMESTAMP,
    order_approved_at              TIMESTAMP,
    order_delivered_carrier_date   TIMESTAMP,
    order_delivered_customer_date  TIMESTAMP,
    order_estimated_delivery_date  TIMESTAMP
);

SELECT COUNT(*) FROM customers;

SELECT COUNT(*) FROM orders;
--#1 how many orders are in each status
SELECT order_status, count(*) as orders
from orders
group by order_status
order by orders desc; 
--this gives the stages of teh order lifecycle, which is the funnel w'll build. expect "delivered" to be the vast majority.

--#2 what period does the data cover
select min(order_purchase_timestamp) as first_order,
       max(order_purchase_timestamp) as last_order
from orders;	
-- this tell how many months of history we have to work with.

--#3 how many orders vs. how many actual people?
select count(*) as customer_rows,
       count (distinct customer_unique_id) as real_customers
from customers;	  
--remember from earlier that customer_id is a new id for every order. if real_customer is lower than customer-rows, then the gap is the people ordered more than once, and the gap is the heart of you repeat purchase question.

--4 any missing values in the dates?
select count(*) as total,
       count(order_approved_at) as approved,
	   count(order_delivered_customer_date) as delivered_date
from orders;
--count(coloumn) only counts rows that arent empty, so if a number is lower than total, some orders never reached that stage. thats useful for the funnel.
SELECT * FROM customers WHERE customer_id = 'customer_id';
DELETE FROM customers WHERE customer_id = 'customer_id';

CREATE TABLE order_items (
    order_id            TEXT,
    order_item_id       INT,
    product_id          TEXT,
    seller_id           TEXT,
    shipping_limit_date TIMESTAMP,
    price               NUMERIC(10,2),
    freight_value       NUMERIC(10,2)
);

CREATE TABLE order_payments (
    order_id             TEXT,
    payment_sequential   INT,
    payment_type         TEXT,
    payment_installments INT,
    payment_value        NUMERIC(10,2)
);

select count(*) from order_items;
select count(*) from order_payments;

--------------------------------------------------------------------------

--1. the order funnel
select count(*) as created,
       count(order_approved_at) as approved,
	   count(order_delivered_carrier_date) as shipped,
	   count(order_delivered_customer_date) as delivered,
	   round(100.0 * count(order_delivered_customer_date)/count(*), 1) as pct_delivered
from orders;
--this is the stage-by-stage funnel: created, approved, handed to the carrier, delivered. check where the biggest drop is.

--2. repeat purchase rate
with cust as (
    select c.customer_unique_id, count(distinct o.order_id) as orders
	from orders o
	join customers c on o.customer_id = c.customer_id
	group by 1
)
select count(*) as customers, 
       count(*) filter (where orders > 1) as repeat_customers,
	   round(100.0 * count(*) filter (where orders > 1)/count(*),2) as repeat_rate_pct
from cust;
--this measures your main metric. earlier i said "about 3% of orders", and this query gives the more precise
--version: the share of customers who ordered more than once. expect a low single digit number.

--3. monthly orders and revenue
select date_trunc('month', o.order_purchase_timestamp)::date as month,
       count(distinct o.order_id) as orders,
	   round(sum(oi.price), 2) as revenue
from orders o
join order_items oi on o.order_id=oi.order_id
where o.order_status = 'delivered'
group by 1
order by 1;
--here 'revenue' means item prices only (noshipping) on delivered orders, so write that definition in your notes
--the first few months of 2016 have very few orders, so dont read much into them. ill use this table for 
--dashboard on saturday.