-- TPC-DS table income_band (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_income_band UUID '51210c4a-8bed-5a0f-be25-ec70f83695fa'
(
    ib_income_band_sk Int64,
    ib_lower_bound Nullable(Int64),
    ib_upper_bound Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (ib_income_band_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
