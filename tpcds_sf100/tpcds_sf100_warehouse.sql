-- TPC-DS table warehouse (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_warehouse UUID 'a55d3de7-8ee5-5e2f-894b-caba86e9bfa0'
(
    w_warehouse_sk Int64,
    w_warehouse_id FixedString(16),
    w_warehouse_name Nullable(String),
    w_warehouse_sq_ft Nullable(Int64),
    w_street_number Nullable(FixedString(10)),
    w_street_name Nullable(String),
    w_street_type Nullable(FixedString(15)),
    w_suite_number Nullable(FixedString(10)),
    w_city Nullable(String),
    w_county Nullable(String),
    w_state Nullable(FixedString(2)),
    w_zip Nullable(FixedString(10)),
    w_country Nullable(String),
    w_gmt_offset Nullable(Decimal(5,2))
)
ENGINE = MergeTree
PRIMARY KEY (w_warehouse_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
