-- The loader's ledger: one row a source file, written once its speeches are in.
--
-- 52,000 small XML files is a lot of HTTP requests, so this is what makes a re-run cheap:
-- only the days that are new or newly revised are fetched again.
ATTACH TABLE datasets.hansard_files UUID 'bfcc79b1-9b58-51d5-85d1-ace43e9d2b88'
(
    chamber LowCardinality(String),
    date Date32,
    scrape_version LowCardinality(String),
    speeches UInt32,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (chamber, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
