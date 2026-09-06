-- TPC-DS table customer_address (scale factor 1). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1_customer_address UUID 'fd1314d1-9fb5-5486-ab85-b9260f336d82'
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
