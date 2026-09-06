-- TPC-DS table item (scale factor 100). Columns not marked NOT NULL in the specification are Nullable.
ATTACH TABLE datasets.tpcds_sf100_item UUID 'a26c7225-cda8-5539-8430-b2176e621bac'
(
    i_item_sk Int64,
    i_item_id FixedString(16),
    i_rec_start_date Nullable(Date),
    i_rec_end_date Nullable(Date),
    i_item_desc Nullable(String),
    i_current_price Nullable(Decimal(7,2)),
    i_wholesale_cost Nullable(Decimal(7,2)),
    i_brand_id Nullable(Int64),
    i_brand Nullable(FixedString(50)),
    i_class_id Nullable(Int64),
    i_class Nullable(FixedString(50)),
    i_category_id Nullable(Int64),
    i_category Nullable(FixedString(50)),
    i_manufact_id Nullable(Int64),
    i_manufact Nullable(FixedString(50)),
    i_size Nullable(FixedString(20)),
    i_formulation Nullable(FixedString(20)),
    i_color Nullable(FixedString(20)),
    i_units Nullable(FixedString(10)),
    i_container Nullable(FixedString(10)),
    i_manager_id Nullable(Int64),
    i_product_name Nullable(FixedString(50))
)
ENGINE = MergeTree
PRIMARY KEY (i_item_sk)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
