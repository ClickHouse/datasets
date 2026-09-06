-- TPC-DS table promotion (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_promotion UUID 'c645d17c-f6f4-5820-840a-6ab94c1fabc6'
(
    p_promo_sk Int64,
    p_promo_id FixedString(16),
    p_start_date_sk Nullable(UInt32),
    p_end_date_sk Nullable(UInt32),
    p_item_sk Nullable(Int64),
    p_cost Nullable(Decimal(15,2)),
    p_response_target Nullable(Int64),
    p_promo_name Nullable(FixedString(50)),
    p_channel_dmail Nullable(FixedString(1)),
    p_channel_email Nullable(FixedString(1)),
    p_channel_catalog Nullable(FixedString(1)),
    p_channel_tv Nullable(FixedString(1)),
    p_channel_radio Nullable(FixedString(1)),
    p_channel_press Nullable(FixedString(1)),
    p_channel_event Nullable(FixedString(1)),
    p_channel_demo Nullable(FixedString(1)),
    p_channel_details Nullable(String),
    p_purpose Nullable(FixedString(15)),
    p_discount_active Nullable(FixedString(1))
)
ENGINE = MergeTree
PRIMARY KEY (p_promo_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
