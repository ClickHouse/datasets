-- Star Schema Benchmark: date dimension.
ATTACH TABLE datasets.ssb_sf1000_date UUID '374189e4-1293-51ee-9159-94500afb6a56'
(
    D_DATEKEY Date,
    D_DATE FixedString(18),
    D_DAYOFWEEK LowCardinality(String),
    D_MONTH LowCardinality(String),
    D_YEAR UInt16,
    D_YEARMONTHNUM UInt32,
    D_YEARMONTH LowCardinality(FixedString(7)),
    D_DAYNUMINWEEK UInt8,
    D_DAYNUMINMONTH UInt8,
    D_DAYNUMINYEAR UInt16,
    D_MONTHNUMINYEAR UInt8,
    D_WEEKNUMINYEAR UInt8,
    D_SELLINGSEASON String,
    D_LASTDAYINWEEKFL UInt8,
    D_LASTDAYINMONTHFL UInt8,
    D_HOLIDAYFL UInt8,
    D_WEEKDAYFL UInt8
)
ENGINE = MergeTree
ORDER BY D_DATEKEY
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
