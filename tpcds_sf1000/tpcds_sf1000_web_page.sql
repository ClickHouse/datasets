-- TPC-DS table web_page (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1000_web_page UUID '5e07beba-d3af-5348-922f-4c72e9d98a13'
(
    wp_web_page_sk Int64,
    wp_web_page_id FixedString(16),
    wp_rec_start_date Nullable(Date),
    wp_rec_end_date Nullable(Date),
    wp_creation_date_sk Nullable(UInt32),
    wp_access_date_sk Nullable(UInt32),
    wp_autogen_flag Nullable(FixedString(1)),
    wp_customer_sk Nullable(Int64),
    wp_url Nullable(String),
    wp_type Nullable(FixedString(50)),
    wp_char_count Nullable(Int64),
    wp_link_count Nullable(Int64),
    wp_image_count Nullable(Int64),
    wp_max_ad_count Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (wp_web_page_sk)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
