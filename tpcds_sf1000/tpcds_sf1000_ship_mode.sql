-- TPC-DS table ship_mode (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1000_ship_mode UUID '9019a2cd-a0a2-539e-832e-e6515f5b2a65'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
