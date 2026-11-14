-- The load ledger: one row per year of the hourly archive.
--
-- GHCNh is published as one PSV file per station per year, and the loader asks for them 400 at
-- a time through a brace list, so a year is 250-odd inserts rather than one. Without a record
-- of that, a year is "loaded" as soon as any of those inserts lands: on 2026-10-21 the writer
-- went away at 05:48 and every remaining batch of 1909 failed with a warning, the run carried
-- on to the next year, and the table was left holding 753 million rows of an archive that has
-- about five billion - with 1901 to 1908 looking complete and everything after 1908 missing.
-- A year counts as done here only when every one of its batches returned.
ATTACH TABLE datasets.ghcnh_years UUID '5820ddc0-48b1-59a1-99cd-d9b40d8d5ae5'
(
    year UInt16,
    batches UInt32 COMMENT 'How many brace-list inserts the year was split into',
    batches_failed UInt32 COMMENT 'Nonzero means the year is incomplete and will be loaded again',
    rows UInt64 COMMENT 'Rows in ghcnh for this year after the append',
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY year
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
