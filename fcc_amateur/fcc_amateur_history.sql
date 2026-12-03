-- Every action the FCC has recorded against an amateur license: 5.2 million of them.
--
-- This is the part of the ULS data that is actually a time series. A license row says what is true
-- now; this says what happened and when - issued, renewed, modified, expired, cancelled, a vanity
-- callsign granted, a systematic change applied.
--
--     -- Renewals per month, which is also the shape of the ten-year license term.
--     SELECT toStartOfMonth(log_date) AS m, count() FROM datasets.fcc_amateur_history
--     WHERE code = 'LIREN' GROUP BY m ORDER BY m
--
-- The codes are the FCC's own and it does not publish a complete list. The common ones, by volume
-- in the 2026-10-11 file: LIREN renewed (1,165,516), LIISS issued (951,026), SYSGRT systematic
-- grant (643,596), LIAUA (630,991), LIEXP expired (606,524), LIMOD modified (394,456), LICAN
-- cancelled (227,924), LITIN terminated (188,852), VANGRT vanity granted (186,927).
--
-- Joined to the license table on `usi`, not on callsign: callsigns are reissued and a history row
-- belongs to the license, not to the string.
ATTACH TABLE datasets.fcc_amateur_history UUID '1cfcf182-876c-5838-8d66-04e577882d7f'
(
    usi UInt64,                                 -- the license this happened to
    callsign String,                            -- as it was at the time
    log_date Nullable(Date),
    code LowCardinality(String),
    snapshot_date Date                          -- which weekly file this came from
)
ENGINE = MergeTree
-- ORDER BY usi alone, not (usi, log_date): log_date is Nullable because a handful of history rows
-- have no date, and a nullable sort key needs allow_nullable_key, which would make the table
-- refuse to be copied by the staging swap that loads it. A license has a handful of history rows,
-- so ordering within one buys nothing anyway.
ORDER BY usi
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
