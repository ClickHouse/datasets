-- TPC-DS table household_demographics (scale factor 10). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf10_household_demographics UUID '76f5c240-5f78-5e7e-89d0-2c9265c3dc5e'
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
