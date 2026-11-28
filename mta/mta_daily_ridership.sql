-- MTA daily ridership and traffic since 2020 per mode: subway, bus, LIRR, Metro-North, Access-A-Ride, Staten Island Railway, bridges and tunnels (data.ny.gov sayj-mze2).
ATTACH TABLE datasets.mta_daily_ridership UUID 'fcfc877a-acc2-5d2a-89ed-f875af25bc9b'
(
    date Date,
    mode LowCardinality(String),
    count Nullable(UInt64) COMMENT 'NULL where the source has no figure yet'
)
ENGINE = MergeTree
ORDER BY (mode, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
