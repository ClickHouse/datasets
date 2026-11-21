-- Which units of each upstream feed have been loaded, and which are known never to have existed.
--
-- This is what keeps the table gap-free. The loader used to resume from `max(date) + 1`, which
-- quietly loses any day the source could not supply: once the cursor moves past it, nothing ever
-- looks at it again. adsb.lol has had outages - 2026-05-05 is a 236 MB fragment of a 3.5 GB day,
-- 2026-05-06 does not exist at all - and a cursor turns those into permanent holes.
--
-- With a ledger the loop runs over every unit from the first to today and skips only what this
-- table accounts for, so a day that failed for any transient reason is simply retried on the next
-- run. `absent` is the deliberate escape hatch: a unit upstream never published, recorded after a
-- week of trying so the loop stops retrying it, and visible in the monitor so the hole is a known
-- one rather than a silent one.
ATTACH TABLE datasets.adsb_loads UUID 'd87422de-635d-584b-b0af-ce1f9c04edad'
(
    data_source Enum8('' = 1, 'adsb.lol' = 2, 'adsbexchange' = 3, 'airplanes.live' = 4),
    unit Date COMMENT 'the day for adsb.lol, the first of the month for adsbexchange',
    status Enum8('loaded' = 1, 'absent' = 2) COMMENT 'absent: upstream never published it',
    rows_loaded UInt64,
    note String COMMENT 'why, when the status is absent',
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (data_source, unit)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
