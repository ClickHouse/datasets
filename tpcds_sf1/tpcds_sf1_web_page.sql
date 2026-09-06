-- TPC-DS table web_page (scale factor 1). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1_web_page UUID 'f4db25fb-c9f7-5b13-b2b2-2cb30556d98f'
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
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
