-- TPC-DS table customer (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1000_customer UUID 'c37df65f-b949-5475-8cb1-1625bb2c40ac'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
