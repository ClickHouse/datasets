-- TPC-H table supplier (scale factor 100).
ATTACH TABLE datasets.tpch_supplier UUID '6b91c942-4972-516f-ba1a-ee0868c36d1f'
(
    s_suppkey UInt32,
    s_name FixedString(25),
    s_address String,
    s_nationkey UInt32,
    s_phone FixedString(15),
    s_acctbal Decimal(12,
    2),
    s_comment String
)
ENGINE = MergeTree
PRIMARY KEY (s_suppkey)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
