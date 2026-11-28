-- The load ledger for kexp_plays: one row per calendar month (UTC), replaced each time the month
-- is reloaded.
--
-- The plays endpoint gives no count, so the count here is the loader's own: each month is read as
-- one request per UTC day, and a request whose page is not full is the whole of its day by
-- construction (see kexp/fetch.py). `plays` is therefore what the API held for that month at
-- `loaded_at`, and the monitor asserts that kexp_plays FINAL holds exactly that many for every
-- month - which is what catches an insert that wrote less than it was given, a month that never
-- finished, or a reload that left duplicates behind.
--
-- The current month and the one before it are reloaded daily, and the update also reloads the
-- month whose ledger row is oldest, so the whole archive is re-read about once a year and edits to
-- old plays arrive eventually.
ATTACH TABLE datasets.kexp_plays_months UUID 'c747b51e-cc27-5a2d-89ac-4ffca91b730b'
(
    month Date COMMENT 'first day of the UTC month',
    plays UInt32 COMMENT 'plays the API returned with an airdate in the month',
    requests UInt32 COMMENT 'API requests it took, retries included',
    deleted UInt32 COMMENT 'plays in the table that the API now answers 404 for; tombstoned',
    moved UInt32 COMMENT 'plays whose airdate was edited out of this month; reloaded in their new month',
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY month
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
