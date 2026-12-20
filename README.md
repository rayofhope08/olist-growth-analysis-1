# Olist Growth Analysis

Funnel, retention and growth analysis of ~100k Brazilian e-commerce orders
(SQL on PostgreSQL, dashboard in Power BI).

**Business question:** Where does a Brazilian e-commerce marketplace lose
customers, and what could increase repeat purchases?

**Data:** Brazilian E-Commerce Public Dataset by Olist (Kaggle), Sep 2016 -
Oct 2018, CC BY-NC-SA 4.0. Data is not included in this repo.

**Tools:** PostgreSQL, pgAdmin, Power BI

## Key findings
- 97.0% of orders reach delivery; the biggest drop is approval to shipping (1,623 orders)
- Only 3.12% of customers (2,997 of 96,096) ordered more than once
- Fewer than 1% of customers return in the month after their first purchase, across cohorts
- Late first deliveries are linked to a slightly lower repeat rate (2.55% vs 3.04%); this is observational, not proof of cause
- Orders grew through 2017 and flattened in 2018; 2016 data is too sparse to read trends from

## Dashboard
![Dashboard page 1](dashboard_page1.png)
![Dashboard page 2](dashboard_page2.png)

## Proposed experiment (not run)
A time-limited voucher sent 7 days after delivery, tested against no voucher,
measuring the 60-day repeat purchase rate. Details are in the case study.

## Files
- `olist_analysis.sql`: all queries, in order
- `Olist_Growth_Analysis_Case_Study.docx`: full write-up

## Limitations
The dataset has no marketing or website-visit data, so the funnel is the order
lifecycle. Data is from 2016-2018.
