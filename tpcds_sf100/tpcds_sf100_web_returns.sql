-- TPC-DS table web_returns (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_web_returns UUID 'f437be79-0eb0-5915-9c18-9f4d6575016c'
(
    wr_returned_date_sk Nullable(UInt32),
    wr_returned_time_sk Nullable(UInt32),
    wr_item_sk Int64,
    wr_refunded_customer_sk Nullable(Int64),
    wr_refunded_cdemo_sk Nullable(Int64),
    wr_refunded_hdemo_sk Nullable(Int64),
    wr_refunded_addr_sk Nullable(Int64),
    wr_returning_customer_sk Nullable(Int64),
    wr_returning_cdemo_sk Nullable(Int64),
    wr_returning_hdemo_sk Nullable(Int64),
    wr_returning_addr_sk Nullable(Int64),
    wr_web_page_sk Nullable(Int64),
    wr_reason_sk Nullable(Int64),
    wr_order_number Int64,
    wr_return_quantity Nullable(Int64),
    wr_return_amt Nullable(Decimal(7,2)),
    wr_return_tax Nullable(Decimal(7,2)),
    wr_return_amt_inc_tax Nullable(Decimal(7,2)),
    wr_fee Nullable(Decimal(7,2)),
    wr_return_ship_cost Nullable(Decimal(7,2)),
    wr_refunded_cash Nullable(Decimal(7,2)),
    wr_reversed_charge Nullable(Decimal(7,2)),
    wr_account_credit Nullable(Decimal(7,2)),
    wr_net_loss Nullable(Decimal(7,2))
)
ENGINE = MergeTree
PRIMARY KEY (wr_item_sk, wr_order_number)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
