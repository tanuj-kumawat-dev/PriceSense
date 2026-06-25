-- Project PriceSense: SQL Codebase
-- Script 02: Demand Bucketing and Price Thresholds

DROP VIEW IF EXISTS view_absolute_demand_single;
DROP VIEW IF EXISTS view_absolute_demand_4pack;
DROP VIEW IF EXISTS view_absolute_demand_12pack;
DROP VIEW IF EXISTS view_normalized_demand;

-- 1. Absolute Price Buckets for Single Pack Size
CREATE VIEW view_absolute_demand_single AS
SELECT 
    CASE 
      WHEN price <= 5.0 THEN '01. $0-$5'
      WHEN price <= 10.0 THEN '02. $5-$10'
      WHEN price <= 15.0 THEN '03. $10-$15'
      WHEN price <= 20.0 THEN '04. $15-$20'
      WHEN price <= 25.0 THEN '05. $20-$25'
      WHEN price <= 30.0 THEN '06. $25-$30'
      ELSE '07. $30+'
    END as price_bucket,
    COUNT(DISTINCT order_id) as total_orders,
    SUM(quantity) as net_quantity,
    SUM(transaction_revenue) as net_revenue,
    AVG(price) as average_price
FROM view_cleaned_transactions t
JOIN view_cleaned_products p ON t.product_id = p.product_id
WHERE p.pack_size = 'Single'
GROUP BY price_bucket;

-- 2. Absolute Price Buckets for 4-Pack Size
CREATE VIEW view_absolute_demand_4pack AS
SELECT 
    CASE 
      WHEN price <= 20.0 THEN '01. $0-$20'
      WHEN price <= 30.0 THEN '02. $20-$30'
      WHEN price <= 40.0 THEN '03. $30-$40'
      WHEN price <= 50.0 THEN '04. $40-$50'
      WHEN price <= 60.0 THEN '05. $50-$60'
      WHEN price <= 70.0 THEN '06. $60-$70'
      ELSE '07. $70+'
    END as price_bucket,
    COUNT(DISTINCT order_id) as total_orders,
    SUM(quantity) as net_quantity,
    SUM(transaction_revenue) as net_revenue,
    AVG(price) as average_price
FROM view_cleaned_transactions t
JOIN view_cleaned_products p ON t.product_id = p.product_id
WHERE p.pack_size = '4-Pack'
GROUP BY price_bucket;

-- 3. Absolute Price Buckets for 12-Pack Size
CREATE VIEW view_absolute_demand_12pack AS
SELECT 
    CASE 
      WHEN price <= 60.0 THEN '01. $0-$60'
      WHEN price <= 80.0 THEN '02. $60-$80'
      WHEN price <= 100.0 THEN '03. $80-$100'
      WHEN price <= 120.0 THEN '04. $100-$120'
      WHEN price <= 140.0 THEN '05. $120-$140'
      WHEN price <= 160.0 THEN '06. $140-$160'
      ELSE '07. $160+'
    END as price_bucket,
    COUNT(DISTINCT order_id) as total_orders,
    SUM(quantity) as net_quantity,
    SUM(transaction_revenue) as net_revenue,
    AVG(price) as average_price
FROM view_cleaned_transactions t
JOIN view_cleaned_products p ON t.product_id = p.product_id
WHERE p.pack_size = '12-Pack'
GROUP BY price_bucket;

-- 4. Normalized Price Ratio Buckets (Across All Products)
-- Normalized price ratio = actual price / median price
-- Bins are sized at 0.1 intervals (e.g. 0.70-0.80, 0.80-0.90, etc.)
CREATE VIEW view_normalized_demand AS
SELECT 
    CASE 
      WHEN price / median_price <= 0.60 THEN '01. Ratio <= 0.6'
      WHEN price / median_price <= 0.70 THEN '02. Ratio 0.6-0.7'
      WHEN price / median_price <= 0.80 THEN '03. Ratio 0.7-0.8'
      WHEN price / median_price <= 0.90 THEN '04. Ratio 0.8-0.9'
      WHEN price / median_price <= 1.00 THEN '05. Ratio 0.9-1.0'
      WHEN price / median_price <= 1.10 THEN '06. Ratio 1.0-1.1'
      WHEN price / median_price <= 1.20 THEN '07. Ratio 1.1-1.2'
      WHEN price / median_price <= 1.30 THEN '08. Ratio 1.2-1.3'
      WHEN price / median_price <= 1.40 THEN '09. Ratio 1.3-1.4'
      ELSE '10. Ratio 1.4+'
    END as price_ratio_bucket,
    COUNT(DISTINCT order_id) as total_orders,
    SUM(quantity) as net_quantity,
    SUM(transaction_revenue) as net_revenue,
    AVG(price / median_price) as avg_ratio
FROM view_cleaned_transactions
GROUP BY price_ratio_bucket;
