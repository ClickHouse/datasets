-- TPC-DS table income_band (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1000_income_band UUID '579dc03b-5201-587d-a799-8e48d58fd4c2'
(
    ib_income_band_sk Int64,
    ib_lower_bound Nullable(Int64),
    ib_upper_bound Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (ib_income_band_sk)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
