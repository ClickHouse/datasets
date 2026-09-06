-- Coffee shop benchmark: the product catalogue, versioned by from_date/to_date.
ATTACH TABLE datasets.coffeeshop_dim_products UUID '5694cf77-f023-5e0b-adae-d37f80b05caa'
(
    record_id String,
    product_id String,
    name LowCardinality(String),
    category LowCardinality(String),
    subcategory LowCardinality(String),
    standard_cost Float64,
    standard_price Float64,
    from_date Date,
    to_date Date
)
ENGINE = MergeTree
ORDER BY (product_id, from_date)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
