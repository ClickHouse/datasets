-- Tranco: a research-oriented top-1-million websites ranking, daily since 2019.
ATTACH TABLE datasets.tranco UUID '66ba8a64-ea36-5c46-884e-57f58b978128'
(
    date Date,
    rank UInt32,
    domain LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (domain, date)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 300;
