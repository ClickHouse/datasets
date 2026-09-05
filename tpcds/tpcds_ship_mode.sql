-- TPC-DS table ship_mode (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_ship_mode UUID 'c37af2ed-b919-5e9c-b735-0eb7097f257e'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
