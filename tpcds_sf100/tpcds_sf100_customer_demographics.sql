-- TPC-DS table customer_demographics (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_customer_demographics UUID '8556c295-1b43-5235-8153-67d9431ea882'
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
