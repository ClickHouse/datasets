-- TPC-DS table warehouse (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1000_warehouse UUID '773a5031-8735-5b1f-b202-8a7cbd270dd0'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
