-- Project PriceSense: SQL Codebase
-- Script 04: Contextual Pricing (Geography and Occasion)

DROP VIEW IF EXISTS view_geographic_pricing;
DROP VIEW IF EXISTS view_city_tier_pricing;
DROP VIEW IF EXISTS view_occasion_pricing;
DROP VIEW IF EXISTS view_occasion_persona_pricing;

-- 1. Sales and Price Premium by State
-- Highlights premium (margin-driven) vs discount (volume-driven) states
CREATE VIEW view_geographic_pricing AS
SELECT 
    g.state,
    COUNT(DISTINCT t.order_id) as total_orders,
    SUM(t.quantity) as net_quantity,
    SUM(t.transaction_revenue) as net_revenue,
    AVG(t.price / t.median_price) as avg_price_ratio,
    SUM(t.transaction_revenue) / SUM(t.quantity) as avg_unit_price
FROM view_cleaned_transactions t
JOIN view_cleaned_geography g ON t.order_id = g.order_id
GROUP BY g.state;

-- 2. Sales and Price Premium by City Tier
-- Evaluates purchasing power by tier
CREATE VIEW view_city_tier_pricing AS
SELECT 
    g.city_tier,
    COUNT(DISTINCT t.order_id) as total_orders,
    SUM(t.quantity) as net_quantity,
    SUM(t.transaction_revenue) as net_revenue,
    AVG(t.price / t.median_price) as avg_price_ratio,
    SUM(t.transaction_revenue) / SUM(t.quantity) as avg_unit_price
FROM view_cleaned_transactions t
JOIN view_cleaned_geography g ON t.order_id = g.order_id
GROUP BY g.city_tier;

-- 3. Sales and Price Premium by Occasion
-- Identifies premium-tolerance occasions (e.g. immediate/convenience demand vs. casual consumption)
CREATE VIEW view_occasion_pricing AS
SELECT 
    g.occasion,
    COUNT(DISTINCT t.order_id) as total_orders,
    SUM(t.quantity) as net_quantity,
    SUM(t.transaction_revenue) as net_revenue,
    AVG(t.price / t.median_price) as avg_price_ratio,
    SUM(t.transaction_revenue) / SUM(t.quantity) as avg_unit_price
FROM view_cleaned_transactions t
JOIN view_cleaned_geography g ON t.order_id = g.order_id
GROUP BY g.occasion;

-- 4. Occasion and Persona Intersection
-- Analyzes how specific personas behave under different consumption occasions
CREATE VIEW view_occasion_persona_pricing AS
SELECT 
    g.occasion,
    c.persona,
    COUNT(DISTINCT t.order_id) as total_orders,
    SUM(t.quantity) as net_quantity,
    SUM(t.transaction_revenue) as net_revenue,
    AVG(t.price / t.median_price) as avg_price_ratio
FROM view_cleaned_transactions t
JOIN view_cleaned_geography g ON t.order_id = g.order_id
JOIN view_cleaned_consumers c ON t.user_id = c.user_id
GROUP BY g.occasion, c.persona;
