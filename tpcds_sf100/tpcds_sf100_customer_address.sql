-- TPC-DS table customer_address (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_customer_address UUID '50a2ce2f-df81-5189-8271-ee66fcf6ec57'
(
    ca_address_sk Int64,
    ca_address_id FixedString(16),
    ca_street_number Nullable(FixedString(10)),
    ca_street_name Nullable(String),
    ca_street_type Nullable(FixedString(15)),
    ca_suite_number Nullable(FixedString(10)),
    ca_city Nullable(String),
    ca_county Nullable(String),
    ca_state Nullable(FixedString(2)),
    ca_zip Nullable(FixedString(10)),
    ca_country Nullable(String),
    ca_gmt_offset Nullable(Decimal(5,2)),
    ca_location_type Nullable(FixedString(20))
)
ENGINE = MergeTree
PRIMARY KEY (ca_address_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
