-- KEXP's weekly schedule: which program and host hold which hour of which weekday, and since when.
-- About sixty rows; on 2026-11-28 every one was current (no end_date). Rebuilt daily from
-- https://api.kexp.org/v2/timeslots/.
--
-- The times of day are Seattle local time, as the API gives them, and kept as the strings it gives:
-- a slot that runs past midnight has an end_time smaller than its start_time.
ATTACH TABLE datasets.kexp_timeslots UUID '71798b9e-fa33-5a78-be10-588f21886c1f'
(
    id UInt32,
    program_id UInt32 COMMENT 'kexp_programs.id',
    program_name LowCardinality(String),
    program_tags String,
    host_ids Array(UInt32) COMMENT 'kexp_hosts.id',
    host_names Array(String),
    weekday UInt8 COMMENT 'as the API numbers it: 1 = Monday ... 7 = Sunday',
    start_date Nullable(Date32) COMMENT 'first day the slot applied',
    end_date Nullable(Date32) COMMENT 'last day it applied; NULL while current',
    start_time String COMMENT 'HH:MM:SS, Seattle time',
    end_time String,
    duration String COMMENT 'HH:MM:SS'
)
ENGINE = MergeTree
ORDER BY (weekday, start_time, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
