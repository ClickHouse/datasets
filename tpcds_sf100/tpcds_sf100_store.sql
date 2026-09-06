-- TPC-DS table store (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_store UUID '9c103b12-ab3f-5396-86cb-3ffe0074d0a1'
(
    s_store_sk Int64,
    s_store_id FixedString(16),
    s_rec_start_date Nullable(Date),
    s_rec_end_date Nullable(Date),
    s_closed_date_sk Nullable(UInt32),
    s_store_name Nullable(String),
    s_number_employees Nullable(Int64),
    s_floor_space Nullable(Int64),
    s_hours Nullable(FixedString(20)),
    s_manager Nullable(String),
    s_market_id Nullable(Int64),
    s_geography_class Nullable(String),
    s_market_desc Nullable(String),
    s_market_manager Nullable(String),
    s_division_id Nullable(Int64),
    s_division_name Nullable(String),
    s_company_id Nullable(Int64),
    s_company_name Nullable(String),
    s_street_number Nullable(String),
    s_street_name Nullable(String),
    s_street_type Nullable(FixedString(15)),
    s_suite_number Nullable(FixedString(10)),
    s_city Nullable(String),
    s_county Nullable(String),
    s_state Nullable(FixedString(2)),
    s_zip Nullable(FixedString(10)),
    s_country Nullable(String),
    s_gmt_offset Nullable(Decimal(5,2)),
    s_tax_percentage Nullable(Decimal(5,2))
)
ENGINE = MergeTree
PRIMARY KEY (s_store_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
