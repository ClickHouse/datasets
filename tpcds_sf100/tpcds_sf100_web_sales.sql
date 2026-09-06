-- TPC-DS table web_sales (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_web_sales UUID '05ebcc35-1201-51d4-9395-3d722738a340'
(
    ws_sold_date_sk Nullable(UInt32),
    ws_sold_time_sk Nullable(UInt32),
    ws_ship_date_sk Nullable(UInt32),
    ws_item_sk Int64,
    ws_bill_customer_sk Nullable(Int64),
    ws_bill_cdemo_sk Nullable(Int64),
    ws_bill_hdemo_sk Nullable(Int64),
    ws_bill_addr_sk Nullable(Int64),
    ws_ship_customer_sk Nullable(Int64),
    ws_ship_cdemo_sk Nullable(Int64),
    ws_ship_hdemo_sk Nullable(Int64),
    ws_ship_addr_sk Nullable(Int64),
    ws_web_page_sk Nullable(Int64),
    ws_web_site_sk Nullable(Int64),
    ws_ship_mode_sk Nullable(Int64),
    ws_warehouse_sk Nullable(Int64),
    ws_promo_sk Nullable(Int64),
    ws_order_number Int64,
    ws_quantity Nullable(Int64),
    ws_wholesale_cost Nullable(Decimal(7,2)),
    ws_list_price Nullable(Decimal(7,2)),
    ws_sales_price Nullable(Decimal(7,2)),
    ws_ext_discount_amt Nullable(Decimal(7,2)),
    ws_ext_sales_price Nullable(Decimal(7,2)),
    ws_ext_wholesale_cost Nullable(Decimal(7,2)),
    ws_ext_list_price Nullable(Decimal(7,2)),
    ws_ext_tax Nullable(Decimal(7,2)),
    ws_coupon_amt Nullable(Decimal(7,2)),
    ws_ext_ship_cost Nullable(Decimal(7,2)),
    ws_net_paid Nullable(Decimal(7,2)),
    ws_net_paid_inc_tax Nullable(Decimal(7,2)),
    ws_net_paid_inc_ship Nullable(Decimal(7,2)),
    ws_net_paid_inc_ship_tax Nullable(Decimal(7,2)),
    ws_net_profit Nullable(Decimal(7,2))
)
ENGINE = MergeTree
PRIMARY KEY (ws_item_sk, ws_order_number)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
