-- TPC-DS table income_band (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_income_band UUID 'ada16ff6-4206-57ab-9a03-f81cfdda0a81'
(
    ib_income_band_sk Int64,
    ib_lower_bound Nullable(Int64),
    ib_upper_bound Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (ib_income_band_sk)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
