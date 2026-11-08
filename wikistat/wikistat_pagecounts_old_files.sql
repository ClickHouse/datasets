-- The loader's ledger: one row an hourly file, written once its rows are in.
--
-- 77,700-odd files over nine years, so a backfill is resumed from here rather than from
-- max(time): an hour the dumps never published and an hour that failed must look different,
-- and a count of rows per hour is how a truncated download shows up afterwards.
ATTACH TABLE datasets.wikistat_pagecounts_old_files UUID '0073254c-26a8-5e99-bf0b-75f0b02e3711'
(
    hour DateTime,
    rows UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY hour
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
