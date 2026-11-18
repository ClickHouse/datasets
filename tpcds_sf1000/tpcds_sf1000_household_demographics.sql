-- TPC-DS table household_demographics (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1000_household_demographics UUID 'ee00475d-01fc-5348-94b3-4f851117c46a'
(
    hd_demo_sk Int64,
    hd_income_band_sk Nullable(Int64),
    hd_buy_potential Nullable(FixedString(15)),
    hd_dep_count Nullable(Int64),
    hd_vehicle_count Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (hd_demo_sk)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
