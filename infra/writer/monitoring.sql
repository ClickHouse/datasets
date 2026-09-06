-- Health of every dataset, appended by lib/monitor-all.sh --record.
-- Lives in the shared database so that readers can check freshness/quality too.
ATTACH TABLE datasets.monitoring UUID '5a637b12-ed80-5b44-90ec-51603caa7082'
(
    time DateTime DEFAULT now(),
    dataset LowCardinality(String),
    ok Bool,
    message String
)
ENGINE = MergeTree
ORDER BY (dataset, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
