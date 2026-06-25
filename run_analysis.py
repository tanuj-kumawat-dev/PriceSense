import sqlite3
import pandas as pd
import numpy as np
import os
import statsmodels.api as sm

db_path = "pricesense.db"
data_dir = r"c:/Users/Lenovo/Downloads/Project PriceSense"
sql_dir = os.path.join(data_dir, "sql")

print("=== Project PriceSense: Starting Analysis Wrapper ===")

# 1. Connect to SQLite
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

# 2. Helper to load CSV
def load_csv(filename, table_name):
    path = os.path.join(data_dir, filename)
    if not os.path.exists(path):
        raise FileNotFoundError(f"Required CSV not found: {path}")
    df = pd.read_csv(path)
    df.to_sql(table_name, conn, if_exists="replace", index=False)
    print(f"  [CSV Loaded] {filename} -> Table '{table_name}' ({len(df)} rows)")

# Load raw tables
print("\n[Step 1] Loading raw CSV files into SQLite...")
load_csv("transactions.csv", "raw_transactions")
load_csv("product_metadata.csv", "raw_product_metadata")
load_csv("consumer_insights.csv", "raw_consumer_insights")
load_csv("geography_occasion.csv", "raw_geography_occasion")
load_csv("competitor_pricing.csv", "raw_competitor_pricing")

# 3. Helper to execute SQL script containing multiple statements
def execute_sql_file(filename):
    path = os.path.join(sql_dir, filename)
    if not os.path.exists(path):
        raise FileNotFoundError(f"SQL script not found: {path}")
    with open(path, 'r') as file:
        sql_content = file.read()
    # Split by semicolon, filter empty statements
    statements = [stmt.strip() for stmt in sql_content.split(';') if stmt.strip()]
    for stmt in statements:
        cursor.execute(stmt)
    conn.commit()
    print(f"  [SQL Executed] {filename}")

# Run SQL scripts
print("\n[Step 2] Executing SQL codebase for cleaning and view generation...")
execute_sql_file("01_data_cleaning.sql")
execute_sql_file("02_demand_bucketing.sql")
execute_sql_file("03_persona_sensitivity.sql")
execute_sql_file("04_contextual_optimization.sql")
execute_sql_file("05_competitor_benchmarking.sql")

# 4. Run Elasticity Regressions in Python
print("\n[Step 3] Estimating Price Elasticity of Demand using OLS Log-Log Models...")

# Fetch transaction records
query = """
SELECT 
  t.product_id,
  t.price,
  t.quantity,
  c.persona,
  c.trend_affinity,
  CASE 
    WHEN TRIM(p.category) IN ('Proten Shake', 'Protein Shake') THEN 'Protein Shake'
    WHEN TRIM(p.category) IN ('Protein bar', 'Protein bar ', 'Protein Bar') THEN 'Protein Bar'
    ELSE TRIM(p.category)
  END as clean_category,
  t.median_price
FROM cleaned_transactions t
JOIN cleaned_products p ON t.product_id = p.product_id
JOIN cleaned_consumers c ON t.user_id = c.user_id
WHERE t.quantity > 0 AND t.quantity < 100
"""
df_tx = pd.read_sql_query(query, conn)

df_tx['price_ratio'] = df_tx['price'] / df_tx['median_price']
df_tx['price_ratio_grouped'] = np.round(df_tx['price_ratio'], 2)

elasticity_results = []

def estimate_elasticity(subset_df, group_name, group_val):
    # Group to get total quantity sold at each price ratio per product
    agg = subset_df.groupby(['product_id', 'price_ratio_grouped']).agg({
        'quantity': 'sum',
        'price_ratio': 'mean'
    }).reset_index()
    
    agg = agg[agg['quantity'] > 0]
    if len(agg) < 10:
        return None
    
    agg['ln_qty'] = np.log(agg['quantity'])
    agg['ln_price_ratio'] = np.log(agg['price_ratio'])
    
    # OLS with product fixed effects (dummies)
    dummies = pd.get_dummies(agg['product_id'], drop_first=True)
    X = sm.add_constant(agg[['ln_price_ratio']])
    X = pd.concat([X, dummies], axis=1)
    
    # Convert boolean to float
    for col in X.columns:
        if X[col].dtype == bool:
            X[col] = X[col].astype(float)
            
    y = agg['ln_qty']
    
    model = sm.OLS(y, X).fit()
    beta = model.params['ln_price_ratio']
    se = model.bse['ln_price_ratio']
    p_val = model.pvalues['ln_price_ratio']
    
    elasticity_results.append({
        "Segment Type": group_name,
        "Segment Value": group_val,
        "Elasticity": beta,
        "Std Error": se,
        "P-value": p_val,
        "Observations": len(agg)
    })
    return beta

# Run regressions for personas
for persona in df_tx['persona'].unique():
    if persona != 'Unknown':
        estimate_elasticity(df_tx[df_tx['persona'] == persona], "Persona", persona)

# Run regressions for categories
for cat in df_tx['clean_category'].unique():
    if cat != 'Unknown':
        estimate_elasticity(df_tx[df_tx['clean_category'] == cat], "Product Category", cat)

# Run regressions for trend affinities
for aff in df_tx['trend_affinity'].unique():
    estimate_elasticity(df_tx[df_tx['trend_affinity'] == aff], "Trend Affinity", aff)

df_elasticity = pd.DataFrame(elasticity_results)
print("\nEstimated Elasticities Table:")
print(df_elasticity.to_string(index=False))

# 5. Extract Optimal Prices by Category & Pack Size
print("\n[Step 4] Querying Cleaned Optimal Price Points...")
query_opt = """
WITH cleaned_tx AS (
  SELECT 
    t.product_id,
    CASE 
      WHEN TRIM(p.category) IN ('Proten Shake', 'Protein Shake') THEN 'Protein Shake'
      WHEN TRIM(p.category) IN ('Protein bar', 'Protein bar ', 'Protein Bar') THEN 'Protein Bar'
      ELSE TRIM(p.category)
    END as clean_category,
    p.pack_size,
    t.price,
    t.quantity,
    t.price * t.quantity as revenue
  FROM cleaned_transactions t
  JOIN cleaned_products p ON t.product_id = p.product_id
  WHERE t.quantity > 0 AND t.quantity < 100 AND p.category <> 'Unknown'
),
binned_tx AS (
  SELECT 
    clean_category,
    pack_size,
    price,
    quantity,
    revenue,
    CASE 
      WHEN pack_size = 'Single' THEN ROUND(price, 0)
      WHEN pack_size = '4-Pack' THEN ROUND(price / 2.0, 0) * 2.0
      WHEN pack_size = '12-Pack' THEN ROUND(price / 5.0, 0) * 5.0
    END as price_bin
  FROM cleaned_tx
),
bin_stats AS (
  SELECT 
    clean_category,
    pack_size,
    price_bin,
    SUM(quantity) as total_qty,
    SUM(revenue) as total_revenue,
    COUNT(*) as tx_count
  FROM binned_tx
  GROUP BY clean_category, pack_size, price_bin
),
ranked_bins AS (
  SELECT 
    clean_category,
    pack_size,
    price_bin,
    total_qty,
    total_revenue,
    tx_count,
    ROW_NUMBER() OVER (PARTITION BY clean_category, pack_size ORDER BY total_revenue DESC) as revenue_rank
  FROM bin_stats
)
SELECT 
  clean_category as category,
  pack_size,
  price_bin as optimal_price_bin,
  total_qty as bin_qty,
  total_revenue as bin_revenue,
  tx_count as bin_tx_count
FROM ranked_bins
WHERE revenue_rank = 1
ORDER BY pack_size, bin_revenue DESC;
"""
df_opt = pd.read_sql_query(query_opt, conn)
print(df_opt.to_string(index=False))

# 6. Export all results to folder for slide deck reference
print("\n[Step 5] Exporting key analytical views for report preparation...")
os.makedirs(os.path.join(data_dir, "outputs"), exist_ok=True)

df_elasticity.to_csv(os.path.join(data_dir, "outputs/elasticity_results.csv"), index=False)
df_opt.to_csv(os.path.join(data_dir, "outputs/optimal_prices.csv"), index=False)

# Export state results
df_state = pd.read_sql_query("SELECT * FROM view_geographic_pricing ORDER BY avg_price_ratio DESC", conn)
df_state.to_csv(os.path.join(data_dir, "outputs/geographic_pricing.csv"), index=False)

# Export occasion results
df_occ = pd.read_sql_query("SELECT * FROM view_occasion_pricing ORDER BY avg_price_ratio DESC", conn)
df_occ.to_csv(os.path.join(data_dir, "outputs/occasion_pricing.csv"), index=False)

# Export city tier results
df_tier = pd.read_sql_query("SELECT * FROM view_city_tier_pricing ORDER BY avg_price_ratio DESC", conn)
df_tier.to_csv(os.path.join(data_dir, "outputs/city_tier_pricing.csv"), index=False)

# Export bulk transaction volume stats
df_bulk = pd.read_sql_query("""
SELECT 
  product_id, 
  SUM(quantity) as bulk_qty, 
  SUM(transaction_revenue) as bulk_revenue,
  COUNT(*) as bulk_tx_count
FROM view_bulk_transactions
GROUP BY product_id
ORDER BY bulk_revenue DESC
""", conn)
df_bulk.to_csv(os.path.join(data_dir, "outputs/bulk_transactions.csv"), index=False)

print("\n=== All exports written successfully. Close DB connection. ===")
conn.close()
