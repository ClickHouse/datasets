-- TPC-DS table customer_demographics (scale factor 10). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf10_customer_demographics UUID '45f8985f-e4bf-5935-ae23-b02e5e944b6d'
(
    cd_demo_sk Int64,
    cd_gender Nullable(FixedString(1)),
    cd_marital_status Nullable(FixedString(1)),
    cd_education_status Nullable(FixedString(20)),
    cd_purchase_estimate Nullable(Int64),
    cd_credit_rating Nullable(FixedString(10)),
    cd_dep_count Nullable(Int64),
    cd_dep_employed_count Nullable(Int64),
    cd_dep_college_count Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (cd_demo_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
