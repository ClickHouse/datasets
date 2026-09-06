-- TPC-DS table customer (scale factor 10). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf10_customer UUID '7d5f8e93-2742-52e9-92a1-34662503712d'
(
    c_customer_sk Int64,
    c_customer_id FixedString(16),
    c_current_cdemo_sk Nullable(Int64),
    c_current_hdemo_sk Nullable(Int64),
    c_current_addr_sk Nullable(Int64),
    c_first_shipto_date_sk Nullable(UInt32),
    c_first_sales_date_sk Nullable(UInt32),
    c_salutation Nullable(FixedString(10)),
    c_first_name Nullable(FixedString(20)),
    c_last_name Nullable(FixedString(30)),
    c_preferred_cust_flag Nullable(FixedString(1)),
    c_birth_day Nullable(Int64),
    c_birth_month Nullable(Int64),
    c_birth_year Nullable(Int64),
    c_birth_country Nullable(String),
    c_login Nullable(FixedString(13)),
    c_email_address Nullable(FixedString(50)),
    c_last_review_date_sk Nullable(UInt32)
)
ENGINE = MergeTree
PRIMARY KEY (c_customer_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
