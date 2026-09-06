-- TPC-DS table store_returns (scale factor 10). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf10_store_returns UUID '1647ed3b-447d-5e01-a94c-4292d43f86c4'
(
    sr_returned_date_sk Nullable(UInt32),
    sr_return_time_sk Nullable(UInt32),
    sr_item_sk Int64,
    sr_customer_sk Nullable(Int64),
    sr_cdemo_sk Nullable(Int64),
    sr_hdemo_sk Nullable(Int64),
    sr_addr_sk Nullable(Int64),
    sr_store_sk Nullable(Int64),
    sr_reason_sk Nullable(Int64),
    sr_ticket_number Int64,
    sr_return_quantity Nullable(Int64),
    sr_return_amt Nullable(Decimal(7,2)),
    sr_return_tax Nullable(Decimal(7,2)),
    sr_return_amt_inc_tax Nullable(Decimal(7,2)),
    sr_fee Nullable(Decimal(7,2)),
    sr_return_ship_cost Nullable(Decimal(7,2)),
    sr_refunded_cash Nullable(Decimal(7,2)),
    sr_reversed_charge Nullable(Decimal(7,2)),
    sr_store_credit Nullable(Decimal(7,2)),
    sr_net_loss Nullable(Decimal(7,2))
)
ENGINE = MergeTree
PRIMARY KEY (sr_item_sk, sr_ticket_number)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
