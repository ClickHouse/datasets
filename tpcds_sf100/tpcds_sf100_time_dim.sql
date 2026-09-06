-- TPC-DS table time_dim (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_time_dim UUID 'e12db3a0-5abd-5e88-8a60-014695b0d7bd'
(
    t_time_sk UInt32,
    t_time_id FixedString(16),
    t_time Int64,
    t_hour Nullable(Int64),
    t_minute Nullable(Int64),
    t_second Nullable(Int64),
    t_am_pm Nullable(FixedString(2)),
    t_shift Nullable(FixedString(20)),
    t_sub_shift Nullable(FixedString(20)),
    t_meal_time Nullable(FixedString(20))
)
ENGINE = MergeTree
PRIMARY KEY (t_time_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
