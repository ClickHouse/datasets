-- TPC-DS table catalog_page (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_catalog_page UUID '3594bdf4-eb7a-5ce8-a962-6f054d1c3e7e'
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
