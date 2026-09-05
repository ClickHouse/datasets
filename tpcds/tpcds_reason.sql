-- TPC-DS table reason (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_reason UUID '20aef202-7059-58a4-81b3-21f236bef15e'
(
    r_reason_sk Int64,
    r_reason_id FixedString(16),
    r_reason_desc Nullable(FixedString(100))
)
ENGINE = MergeTree
PRIMARY KEY (r_reason_sk)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
