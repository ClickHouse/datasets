-- TPC-DS table reason (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_reason UUID '1dc71c11-72bb-583d-a96c-691a766b5fe5'
(
    r_reason_sk Int64,
    r_reason_id FixedString(16),
    r_reason_desc Nullable(FixedString(100))
)
ENGINE = MergeTree
PRIMARY KEY (r_reason_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
