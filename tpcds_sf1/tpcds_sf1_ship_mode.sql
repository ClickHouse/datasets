-- TPC-DS table ship_mode (scale factor 1). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1_ship_mode UUID '97b4714a-ee78-5f45-8f4c-a3cf566cb65c'
(
    sm_ship_mode_sk Int64,
    sm_ship_mode_id FixedString(16),
    sm_type Nullable(FixedString(30)),
    sm_code Nullable(FixedString(10)),
    sm_carrier Nullable(FixedString(20)),
    sm_contract Nullable(FixedString(20))
)
ENGINE = MergeTree
PRIMARY KEY (sm_ship_mode_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
