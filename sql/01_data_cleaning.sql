-- Project PriceSense: SQL Codebase
-- Script 01: Data Cleaning and Standardization

-- Drop existing tables/views if they exist
DROP VIEW IF EXISTS view_cleaned_products;
DROP VIEW IF EXISTS view_cleaned_consumers;
DROP VIEW IF EXISTS view_cleaned_geography;
DROP TABLE IF EXISTS table_product_medians;
DROP VIEW IF EXISTS view_cleaned_transactions;
DROP VIEW IF EXISTS view_bulk_transactions;

-- 1. Standardize Product Metadata
-- Fix typos: 'Proten Shake' -> 'Protein Shake', case and space variants of 'Protein Bar'
-- Map missing categories to 'Unknown' and compute pack units
CREATE VIEW view_cleaned_products AS
SELECT 
    TRIM(product_id) as product_id,
    CASE 
        WHEN TRIM(category) IN ('Proten Shake', 'Protein Shake') THEN 'Protein Shake'
        WHEN TRIM(category) IN ('Protein bar', 'Protein bar ', 'Protein Bar') THEN 'Protein Bar'
        WHEN category IS NULL OR TRIM(category) = '' THEN 'Unknown'
        ELSE TRIM(category)
    END as category,
    TRIM(claims) as claims,
    TRIM(ingredient_tags) as ingredient_tags,
    TRIM(pack_size) as pack_size,
    CASE 
        WHEN TRIM(pack_size) = 'Single' THEN 1
        WHEN TRIM(pack_size) = '4-Pack' THEN 4
        WHEN TRIM(pack_size) = '12-Pack' THEN 12
        ELSE 1
    END as pack_units
FROM raw_product_metadata;

-- 2. Standardize Consumer Segments
-- Handle NULL personas and dietary restrictions
CREATE VIEW view_cleaned_consumers AS
SELECT 
    TRIM(user_id) as user_id,
    CASE WHEN persona IS NULL OR TRIM(persona) = '' THEN 'Unknown' ELSE TRIM(persona) END as persona,
    TRIM(trend_affinity) as trend_affinity,
    TRIM(age_group) as age_group,
    TRIM(gender_identity) as gender_identity,
    TRIM(income_bracket) as income_bracket,
    CASE WHEN dietary_restriction IS NULL OR TRIM(dietary_restriction) = '' THEN 'None' ELSE TRIM(dietary_restriction) END as dietary_restriction
FROM raw_consumer_insights;

-- 3. Standardize Geography & Occasion
-- Fix typos: 'Calfornia' -> 'California', 'NY' -> 'New York'
CREATE VIEW view_cleaned_geography AS
SELECT DISTINCT
    TRIM(order_id) as order_id,
    CASE 
        WHEN TRIM(state) IN ('Calfornia', 'California') THEN 'California'
        WHEN TRIM(state) IN ('NY', 'New York') THEN 'New York'
        ELSE TRIM(state)
    END as state,
    CASE WHEN TRIM(city_tier) = 'Unknown' OR TRIM(city_tier) = '' THEN 'Unknown' ELSE TRIM(city_tier) END as city_tier,
    TRIM(occasion) as occasion
FROM raw_geography_occasion;

-- 4. Calculate Product-Specific Median Prices
-- Uses SQLite window function row numbering on positive prices and quantities
CREATE TABLE table_product_medians AS
WITH ranked_prices AS (
  SELECT 
    product_id, 
    ABS(price) as price_val,
    ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY ABS(price)) as row_num,
    COUNT(*) OVER (PARTITION BY product_id) as total_count
  FROM raw_transactions
  WHERE price <> 0 AND quantity <> 0
)
SELECT 
  product_id, 
  AVG(price_val) as median_price
FROM ranked_prices
WHERE row_num IN (total_count / 2 + 1, (total_count - 1) / 2 + 1)
GROUP BY product_id;

-- 5. Standardize & Filter Transactions
-- Correct decimal point shifts (divide by 100 if price > 10x product median)
-- Takes absolute price and retains negative quantity for refund tracking
-- Deduplicates transactions and filters out zero prices and quantity outliers
CREATE VIEW view_cleaned_transactions AS
SELECT DISTINCT
    TRIM(t.order_id) as order_id,
    TRIM(t.user_id) as user_id,
    TRIM(t.product_id) as product_id,
    CASE 
        WHEN ABS(t.price) > 10 * pm.median_price THEN ABS(t.price) / 100.0 
        ELSE ABS(t.price) 
    END as price,
    t.quantity,
    t.timestamp,
    TRIM(t.channel) as channel,
    pm.median_price,
    (CASE WHEN ABS(t.price) > 10 * pm.median_price THEN ABS(t.price) / 100.0 ELSE ABS(t.price) END) * t.quantity as transaction_revenue
FROM raw_transactions t
JOIN table_product_medians pm ON t.product_id = pm.product_id
WHERE t.price <> 0 AND t.quantity <> 0 AND ABS(t.quantity) < 100;

-- 6. Bulk / Wholesale Transactions (Separate View)
-- Retains quantities >= 100 for separate B2B analysis
CREATE VIEW view_bulk_transactions AS
SELECT DISTINCT
    TRIM(t.order_id) as order_id,
    TRIM(t.user_id) as user_id,
    TRIM(t.product_id) as product_id,
    CASE 
        WHEN ABS(t.price) > 10 * pm.median_price THEN ABS(t.price) / 100.0 
        ELSE ABS(t.price) 
    END as price,
    t.quantity,
    t.timestamp,
    TRIM(t.channel) as channel,
    pm.median_price,
    (CASE WHEN ABS(t.price) > 10 * pm.median_price THEN ABS(t.price) / 100.0 ELSE ABS(t.price) END) * t.quantity as transaction_revenue
FROM raw_transactions t
JOIN table_product_medians pm ON t.product_id = pm.product_id
WHERE t.price <> 0 AND t.quantity <> 0 AND ABS(t.quantity) >= 100;
