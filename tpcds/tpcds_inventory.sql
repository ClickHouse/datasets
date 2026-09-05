-- TPC-DS table inventory (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_inventory UUID '79b10b51-e245-5963-a3dd-0e8fef58274c'
(
    inv_date_sk UInt32,
    inv_item_sk Int64,
    inv_warehouse_sk Int64,
    inv_quantity_on_hand Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (inv_date_sk, inv_item_sk, inv_warehouse_sk)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
