-- The loader's ledger: one row a dump file, written once its pages are in.
--
-- A file and not a wiki, because the big ones are split - the English Wikipedia's
-- `pages-meta-current` is 71 of them - and a run that stops has to resume where it stopped.
ATTACH TABLE datasets.wikipedia_files UUID '672e5891-93f5-5066-8e67-24db412451e3'
(
    wiki LowCardinality(String),
    dump_date Date,
    file String COMMENT 'The file name as the dump publishes it',
    pages UInt64,
    text_bytes UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (wiki, file)
SETTINGS disk = 'wikipedia', refresh_parts_interval = 3600;
