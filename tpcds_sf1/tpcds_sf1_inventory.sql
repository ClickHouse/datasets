-- TPC-DS table inventory (scale factor 1). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1_inventory UUID '2f30c034-7660-59b5-8f8c-675f9079e8ee'
(
    inv_date_sk UInt32,
    inv_item_sk Int64,
    inv_warehouse_sk Int64,
    inv_quantity_on_hand Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (inv_date_sk, inv_item_sk, inv_warehouse_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
