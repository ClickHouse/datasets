-- TPC-DS table catalog_page (scale factor 10). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf10_catalog_page UUID 'f0f0814b-0069-5783-94c8-f05ce76687bf'
(
    cp_catalog_page_sk Int64,
    cp_catalog_page_id FixedString(16),
    cp_start_date_sk Nullable(UInt32),
    cp_end_date_sk Nullable(UInt32),
    cp_department Nullable(String),
    cp_catalog_number Nullable(Int64),
    cp_catalog_page_number Nullable(Int64),
    cp_description Nullable(String),
    cp_type Nullable(String)
)
ENGINE = MergeTree
PRIMARY KEY (cp_catalog_page_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
