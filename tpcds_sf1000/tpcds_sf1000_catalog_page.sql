-- TPC-DS table catalog_page (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1000_catalog_page UUID 'a3a3d7c6-fcb2-53b0-9788-9e06148b5212'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
