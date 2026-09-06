-- TPC-DS table store_sales (scale factor 1). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1_store_sales UUID '4df8a740-3919-5d8d-9cf4-99a3688f14c4'
(
    ss_sold_date_sk Nullable(UInt32),
    ss_sold_time_sk Nullable(UInt32),
    ss_item_sk Int64,
    ss_customer_sk Nullable(Int64),
    ss_cdemo_sk Nullable(Int64),
    ss_hdemo_sk Nullable(Int64),
    ss_addr_sk Nullable(Int64),
    ss_store_sk Nullable(Int64),
    ss_promo_sk Nullable(Int64),
    ss_ticket_number Int64,
    ss_quantity Nullable(Int64),
    ss_wholesale_cost Nullable(Decimal(7,2)),
    ss_list_price Nullable(Decimal(7,2)),
    ss_sales_price Nullable(Decimal(7,2)),
    ss_ext_discount_amt Nullable(Decimal(7,2)),
    ss_ext_sales_price Nullable(Decimal(7,2)),
    ss_ext_wholesale_cost Nullable(Decimal(7,2)),
    ss_ext_list_price Nullable(Decimal(7,2)),
    ss_ext_tax Nullable(Decimal(7,2)),
    ss_coupon_amt Nullable(Decimal(7,2)),
    ss_net_paid Nullable(Decimal(7,2)),
    ss_net_paid_inc_tax Nullable(Decimal(7,2)),
    ss_net_profit Nullable(Decimal(7,2))
)
ENGINE = MergeTree
PRIMARY KEY (ss_item_sk, ss_ticket_number)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
