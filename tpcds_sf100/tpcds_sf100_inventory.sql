-- TPC-DS table inventory (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_inventory UUID '103cc502-fb01-551e-a5a5-cd127e523225'
(
    inv_date_sk UInt32,
    inv_item_sk Int64,
    inv_warehouse_sk Int64,
    inv_quantity_on_hand Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (inv_date_sk, inv_item_sk, inv_warehouse_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
