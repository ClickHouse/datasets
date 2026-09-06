-- TPC-DS table household_demographics (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_household_demographics UUID '4d0050d6-ec0f-5071-b24b-968fa518b3b9'
(
    hd_demo_sk Int64,
    hd_income_band_sk Nullable(Int64),
    hd_buy_potential Nullable(FixedString(15)),
    hd_dep_count Nullable(Int64),
    hd_vehicle_count Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (hd_demo_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
