-- Project PriceSense: SQL Codebase
-- Script 05: Competitor Pricing Benchmarking

DROP VIEW IF EXISTS view_competitor_summary;
DROP VIEW IF EXISTS view_competitor_monthly_trend;

-- 1. Competitor Product Price Corridor Analysis
-- Identifies the min, median, max, and avg price for each competitor product
CREATE VIEW view_competitor_summary AS
WITH ranked_comp_prices AS (
  SELECT 
    competitor_product_id,
    price,
    ROW_NUMBER() OVER (PARTITION BY competitor_product_id ORDER BY price) as row_num,
    COUNT(*) OVER (PARTITION BY competitor_product_id) as total_count
  FROM raw_competitor_pricing
  WHERE price IS NOT NULL AND price > 0
),
comp_medians AS (
  SELECT 
    competitor_product_id, 
    AVG(price) as median_price
  FROM ranked_comp_prices
  WHERE row_num IN (total_count / 2 + 1, (total_count - 1) / 2 + 1)
  GROUP BY competitor_product_id
)
SELECT 
    r.competitor_product_id,
    COUNT(r.price) as observation_count,
    MIN(r.price) as min_price,
    m.median_price as median_price,
    MAX(r.price) as max_price,
    AVG(r.price) as avg_price
FROM raw_competitor_pricing r
JOIN comp_medians m ON r.competitor_product_id = m.competitor_product_id
WHERE r.price IS NOT NULL AND r.price > 0
GROUP BY r.competitor_product_id;

-- 2. Competitor Price Trends Over Time
-- Checks if competitor prices are increasing or decreasing on a monthly basis
CREATE VIEW view_competitor_monthly_trend AS
SELECT 
    strftime('%Y-%m', timestamp) as year_month,
    COUNT(price) as observation_count,
    MIN(price) as min_price,
    AVG(price) as avg_price,
    MAX(price) as max_price
FROM raw_competitor_pricing
WHERE price IS NOT NULL AND price > 0
GROUP BY year_month
ORDER BY year_month;
