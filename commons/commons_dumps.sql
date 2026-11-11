-- The loader's ledger: one row per table per dump applied.
--
-- Two sources, on two cadences, so two dates. The MediaWiki tables come from the monthly
-- commonswiki dump and the structured data from the weekly mediainfo dump; `dump` records
-- which, and a reader comparing a file's columns against its statements should know they may
-- be a few weeks apart.
ATTACH TABLE datasets.commons_dumps UUID '7c9b4f4b-837f-53b8-8fae-596ccc0aa543'
(
    source LowCardinality(String) COMMENT 'commonswiki (the monthly SQL dump) or mediainfo (the weekly structured-data dump)',
    dump String COMMENT 'The dump date as the source names it',
    generated Date,
    table String,
    rows UInt64,
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (source, dump, table)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
