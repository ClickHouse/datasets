-- The load ledger: how many values SMARD returned for each period, region and category.
-- `values` is counted from the response, so the monitor can compare it with the tables.
ATTACH TABLE datasets.smard_loaded UUID '7163634f-3ba8-52c4-b773-24b5d562c8f0'
(
    table LowCardinality(String),
    region LowCardinality(String),
    category LowCardinality(String),
    period_from Date,                           -- German time; a quarter of a year for smard, everything for the others
    period_to Date,                             -- exclusive
    values UInt64,
    checked_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(checked_at)
ORDER BY (table, region, category, period_from)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
