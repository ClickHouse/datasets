-- The load ledger: one row per day of the archive that has been loaded completely.
--
-- files_listed is the day's own inventory (the source's count) and files_loaded what arrived and
-- passed a gzip test; a day is written here only when the two agree, unless a missing file was
-- accepted by hand (GDELT_TV_ACCEPT_MISSING), and the monitor shows any day where they do not.
-- rows_loaded is counted from the downloaded files themselves, not from the insert, because a
-- repeated insert that the deduplication token suppresses writes nothing and is still correct;
-- the monitor reconciles its sum against gdelt_tv_ngrams.
--
-- A ReplacingMergeTree on the day, so a day recorded twice (a run killed between the ledger write
-- and its own cleanup, then repeated) is one row under FINAL.
ATTACH TABLE datasets.gdelt_tv_days UUID 'baa3bc17-62c3-5ad9-af60-ee166f51e8aa'
(
    day Date COMMENT 'the inventory day, YYYYMMDD.txt',
    files_listed UInt32 COMMENT 'n-gram files the inventory lists',
    files_loaded UInt32 COMMENT 'files downloaded, gzip-tested and inserted',
    shows UInt32 COMMENT 'programmes the inventory lists; gdelt_tv_shows has a row for each of them whose files held any rows',
    compressed_bytes UInt64 COMMENT 'size of the files loaded, gzipped',
    rows_loaded UInt64 COMMENT 'rows in the files loaded; the day''s rows in gdelt_tv_ngrams',
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY day
SETTINGS disk = 'datasets', refresh_parts_interval = 3600
COMMENT 'GDELT Television News Ngram 2.0: load ledger, one row per completely loaded day';
