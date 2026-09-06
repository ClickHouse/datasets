-- TPC-DS table call_center (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_call_center UUID '7be0af98-f628-5117-87ca-f008759dfac7'
(
    cc_call_center_sk Int64,
    cc_call_center_id FixedString(16),
    cc_rec_start_date Nullable(Date),
    cc_rec_end_date Nullable(Date),
    cc_closed_date_sk Nullable(UInt32),
    cc_open_date_sk Nullable(UInt32),
    cc_name Nullable(String),
    cc_class Nullable(String),
    cc_employees Nullable(Int64),
    cc_sq_ft Nullable(Int64),
    cc_hours Nullable(FixedString(20)),
    cc_manager Nullable(String),
    cc_mkt_id Nullable(Int64),
    cc_mkt_class Nullable(FixedString(50)),
    cc_mkt_desc Nullable(String),
    cc_market_manager Nullable(String),
    cc_division Nullable(Int64),
    cc_division_name Nullable(String),
    cc_company Nullable(Int64),
    cc_company_name Nullable(FixedString(50)),
    cc_street_number Nullable(FixedString(10)),
    cc_street_name Nullable(String),
    cc_street_type Nullable(FixedString(15)),
    cc_suite_number Nullable(FixedString(10)),
    cc_city Nullable(String),
    cc_county Nullable(String),
    cc_state Nullable(FixedString(2)),
    cc_zip Nullable(FixedString(10)),
    cc_country Nullable(String),
    cc_gmt_offset Nullable(Decimal(5,2)),
    cc_tax_percentage Nullable(Decimal(5,2))
)
ENGINE = MergeTree
PRIMARY KEY (cc_call_center_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
