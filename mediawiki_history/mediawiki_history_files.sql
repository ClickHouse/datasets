-- Provenance of datasets.mediawiki_history: one row per dump file that was loaded.
-- The loader also reads it back to resume an interrupted build.
ATTACH TABLE datasets.mediawiki_history_files UUID 'eba7cd47-4a57-544f-a62c-41aa980f9211'
(
    snapshot LowCardinality(String),
    wiki_db LowCardinality(String),
    time_range LowCardinality(String),
    file String,
    bytes UInt64,
    rows UInt64,
    load_time DateTime DEFAULT now()
)
ENGINE = MergeTree
ORDER BY (snapshot, wiki_db, time_range)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 86400;
