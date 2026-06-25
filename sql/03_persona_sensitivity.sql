-- Project PriceSense: SQL Codebase
-- Script 03: Persona Segmentation and Trend Sensitivity

DROP VIEW IF EXISTS view_persona_demand_single;
DROP VIEW IF EXISTS view_persona_normalized_demand;
DROP VIEW IF EXISTS view_trend_affinity_sensitivity;

-- 1. Demand by Persona in Absolute Price Buckets (Single Pack Size)
CREATE VIEW view_persona_demand_single AS
SELECT 
    c.persona,
    CASE 
      WHEN t.price <= 5.0 THEN '01. $0-$5'
      WHEN t.price <= 10.0 THEN '02. $5-$10'
      WHEN t.price <= 15.0 THEN '03. $10-$15'
      WHEN t.price <= 20.0 THEN '04. $15-$20'
      WHEN t.price <= 25.0 THEN '05. $20-$25'
      WHEN t.price <= 30.0 THEN '06. $25-$30'
      ELSE '07. $30+'
    END as price_bucket,
    COUNT(DISTINCT t.order_id) as total_orders,
    SUM(t.quantity) as net_quantity,
    SUM(t.transaction_revenue) as net_revenue,
    AVG(t.price) as average_price
FROM view_cleaned_transactions t
JOIN view_cleaned_products p ON t.product_id = p.product_id
JOIN view_cleaned_consumers c ON t.user_id = c.user_id
WHERE p.pack_size = 'Single'
GROUP BY c.persona, price_bucket;

-- 2. Demand by Persona in Normalized Price Ratio Buckets
-- Helps compare sensitivity curves directly on a normalized scale
CREATE VIEW view_persona_normalized_demand AS
SELECT 
    c.persona,
    CASE 
      WHEN t.price / t.median_price <= 0.70 THEN '01. Deep Discount (<=0.7)'
      WHEN t.price / t.median_price <= 0.90 THEN '02. Light Discount (0.7-0.9)'
      WHEN t.price / t.median_price <= 1.10 THEN '03. Standard (0.9-1.1)'
      WHEN t.price / t.median_price <= 1.30 THEN '04. Light Premium (1.1-1.3)'
      ELSE '05. High Premium (>1.3)'
    END as price_tier,
    COUNT(DISTINCT t.order_id) as total_orders,
    SUM(t.quantity) as net_quantity,
    SUM(t.transaction_revenue) as net_revenue,
    AVG(t.price / t.median_price) as avg_price_ratio
FROM view_cleaned_transactions t
JOIN view_cleaned_consumers c ON t.user_id = c.user_id
GROUP BY c.persona, price_tier;

-- 3. Trend Affinity Performance
-- Evaluates price premium acceptance and quantity sold by consumer trend affinity
CREATE VIEW view_trend_affinity_sensitivity AS
SELECT 
    c.trend_affinity,
    COUNT(DISTINCT t.order_id) as total_orders,
    SUM(t.quantity) as net_quantity,
    SUM(t.transaction_revenue) as net_revenue,
    AVG(t.price / t.median_price) as avg_price_ratio,
    -- Revenue per unit sold
    SUM(t.transaction_revenue) / SUM(t.quantity) as average_unit_price
FROM view_cleaned_transactions t
JOIN view_cleaned_consumers c ON t.user_id = c.user_id
GROUP BY c.trend_affinity;
