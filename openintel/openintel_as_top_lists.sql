-- The same ranking one level up: which autonomous systems host the popular Web, week by week.
ATTACH TABLE datasets.openintel_as_top_lists UUID '880f54d5-da9f-5b44-b235-f47bb1b858ff'
(
    week_start Date,
    week_end Date,
    ranking LowCardinality(String),          -- 'ranked' or 'presence'
    asns Array(UInt32),                      -- usually one, but a prefix announced by several ASes
                                             -- is one row naming all of them
    weight Float64,
    prefixes Array(String),
    domains Array(String),
    ips Array(String)
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages five to ten object operations a second, and partitioning bought nothing here
-- that the sort key does not: the sort key already starts with week_start
ORDER BY (week_start, ranking, asns)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
