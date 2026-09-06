-- TPC-DS table reason (scale factor 10). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf10_reason UUID '9971099d-b192-5bc0-bd36-9379d4af6bb4'
(
    r_reason_sk Int64,
    r_reason_id FixedString(16),
    r_reason_desc Nullable(FixedString(100))
)
ENGINE = MergeTree
PRIMARY KEY (r_reason_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
