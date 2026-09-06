-- Coffee shop benchmark: the sales fact table, 500 million rows.
ATTACH TABLE datasets.coffeeshop_fact_sales_500m UUID 'd8789eea-af55-5390-9338-d9a159e142bd'
(
    order_id String,
    order_line_id String,
    order_date Date,
    time_of_day LowCardinality(String),
    season LowCardinality(String),
    month Int32,
    location_id String,
    region LowCardinality(String),
    product_name LowCardinality(String),
    quantity Int32,
    sales_amount Float64,
    discount_percentage Int32,
    product_id String
)
ENGINE = MergeTree
ORDER BY (order_date, location_id, product_id)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
