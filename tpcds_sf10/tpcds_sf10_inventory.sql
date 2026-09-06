-- TPC-DS table inventory (scale factor 10). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf10_inventory UUID '1972d82b-3bf9-50d9-a4d3-5bed253e8732'
(
    inv_date_sk UInt32,
    inv_item_sk Int64,
    inv_warehouse_sk Int64,
    inv_quantity_on_hand Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (inv_date_sk, inv_item_sk, inv_warehouse_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
