-- TPC-DS table customer_demographics (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1000_customer_demographics UUID 'be721a22-ccc4-57d9-95de-927bb92dd3e4'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
