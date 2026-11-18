-- Star Schema Benchmark: the fact table (600 M rows at scale factor 100).
ATTACH TABLE datasets.ssb_sf1000_lineorder UUID '63ecc9a1-f16e-5023-9559-c2005452c13c'
(
    LO_ORDERKEY UInt32,
    LO_LINENUMBER UInt8,
    LO_CUSTKEY UInt32,
    LO_PARTKEY UInt32,
    LO_SUPPKEY UInt32,
    LO_ORDERDATE Date,
    LO_ORDERPRIORITY LowCardinality(String),
    LO_SHIPPRIORITY UInt8,
    LO_QUANTITY UInt8,
    LO_EXTENDEDPRICE UInt32,
    LO_ORDTOTALPRICE UInt32,
    LO_DISCOUNT UInt8,
    LO_REVENUE UInt32,
    LO_SUPPLYCOST UInt32,
    LO_TAX UInt8,
    LO_COMMITDATE Date,
    LO_SHIPMODE LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (LO_ORDERDATE, LO_ORDERKEY)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
