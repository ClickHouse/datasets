-- TPC-DS table reason (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1000_reason UUID '49701de9-4c47-5701-98f8-2dcce5353812'
(
    r_reason_sk Int64,
    r_reason_id FixedString(16),
    r_reason_desc Nullable(FixedString(100))
)
ENGINE = MergeTree
PRIMARY KEY (r_reason_sk)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
