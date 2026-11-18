-- TPC-DS table inventory (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf1000_inventory UUID '112118f9-12fe-54c2-a843-17d2aa1fceaf'
(
    inv_date_sk UInt32,
    inv_item_sk Int64,
    inv_warehouse_sk Int64,
    inv_quantity_on_hand Nullable(Int64)
)
ENGINE = MergeTree
PRIMARY KEY (inv_date_sk, inv_item_sk, inv_warehouse_sk)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
