-- TPC-DS table income_band (scale factor 1). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1_income_band UUID 'f5619523-7ad0-559a-9ac6-37ee16ee3ff5'
(
    ib_income_band_sk Int64,
    ib_lower_bound Nullable(Int64),
    ib_upper_bound Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (ib_income_band_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
