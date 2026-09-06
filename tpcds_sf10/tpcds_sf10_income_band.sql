-- TPC-DS table income_band (scale factor 10). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf10_income_band UUID '65191a90-2a0c-5e64-8e24-6a9d54de6dcc'
(
    ib_income_band_sk Int64,
    ib_lower_bound Nullable(Int64),
    ib_upper_bound Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (ib_income_band_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
