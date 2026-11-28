-- The load ledger: one row per daily file of the archive.org item `third-eye`, either kind.
--
-- Keyed on the file name, with the archive's own md5 beside it, because the archive rewrites
-- files: the day's file is usually first uploaded shortly after midnight the next day and then
-- replaced, complete, a day later, and now and then a file is rewritten days or weeks after that
-- (the item's upload history shows 34 of 3,182 raw days last written three or more days late, most
-- in 2020-2021). The loader only takes a file whose mtime has been still for a while, and when the
-- md5 here stops matching the archive's, that day is rebuilt and this row is superseded - hence
-- ReplacingMergeTree on the name, newest load wins. Count it FINAL.
--
-- `lines` and `rows_loaded` are counted independently - the first by awk over the downloaded file,
-- the second from the table after the insert - and the monitor reconciles the sum of
-- `rows_loaded` against the tables, day by day. `lines - rows_loaded` is what the parser refused:
-- lines with fewer than five fields or without a timestamp of the file's own day.
ATTACH TABLE datasets.third_eye_files UUID '3c96bc18-dd20-5abb-8fc8-d0b168add11c'
(
    file String,                                -- YYYY-MM-DD.tsv (raw) or YYYY-MM-DD-tweets.tsv (filtered)
    kind LowCardinality(String),                -- 'chyrons' or 'toots': which table the file went into
    date Date,                                  -- the day the file covers, UTC
    md5 String,                                 -- as the item metadata states it, and verified on download
    bytes UInt64,
    mtime DateTime('UTC'),                      -- the archive's modification time of this version
    lines UInt32,                               -- lines in the file
    rows_loaded UInt32,                         -- rows of that day in the table after the load
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY file
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
