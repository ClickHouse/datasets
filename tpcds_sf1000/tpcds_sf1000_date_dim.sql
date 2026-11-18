-- TPC-DS table date_dim (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1000_date_dim UUID '9a143167-bcb1-5f70-9f88-994bada7d0ab'
(
    d_date_sk UInt32,
    d_date_id FixedString(16),
    -- Date32, not Date: TPC-DS dates its calendar from 1900-01-02 to 2100-01-01 and Date
    -- starts at 1970. The generator emits a real DATE column, so a Date here is rejected
    -- outright ("Input value -25566 is out of allowed Date range") rather than quietly
    -- becoming the epoch, which is what reading the same value out of text would have done.
    d_date Date32,
    d_month_seq Nullable(Int64),
    d_week_seq Nullable(Int64),
    d_quarter_seq Nullable(Int64),
    d_year Nullable(Int64),
    d_dow Nullable(Int64),
    d_moy Nullable(Int64),
    d_dom Nullable(Int64),
    d_qoy Nullable(Int64),
    d_fy_year Nullable(Int64),
    d_fy_quarter_seq Nullable(Int64),
    d_fy_week_seq Nullable(Int64),
    d_day_name Nullable(FixedString(9)),
    d_quarter_name Nullable(FixedString(6)),
    d_holiday Nullable(FixedString(1)),
    d_weekend Nullable(FixedString(1)),
    d_following_holiday Nullable(FixedString(1)),
    d_first_dom Nullable(Int64),
    d_last_dom Nullable(Int64),
    d_same_day_ly Nullable(Int64),
    d_same_day_lq Nullable(Int64),
    d_current_day Nullable(FixedString(1)),
    d_current_week Nullable(FixedString(1)),
    d_current_month Nullable(FixedString(1)),
    d_current_quarter Nullable(FixedString(1)),
    d_current_year Nullable(FixedString(1))
)
ENGINE = MergeTree
PRIMARY KEY (d_date_sk)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
