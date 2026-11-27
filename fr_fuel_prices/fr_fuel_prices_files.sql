-- The yearly archives behind fr_fuel_prices, one row per file, with what the parser counted in it.
--
-- The whole dataset is rebuilt from these files every night, and this table is rebuilt with it, so
-- the counts here are the ones the monitor holds the other tables to: the rows of fr_fuel_prices
-- for a year must equal `prices` for that year, and so on.
ATTACH TABLE datasets.fr_fuel_prices_files UUID 'bc0e7821-273e-5f7f-be16-78ef770f0e38'
(
    year UInt16,
    url String,
    bytes UInt64 COMMENT 'Size of the zip as downloaded',
    last_modified Nullable(DateTime) COMMENT 'The server''s Last-Modified for the zip',
    prices UInt64,
    stations UInt64,
    outages UInt64,
    closures UInt64,
    loaded_at DateTime
)
ENGINE = MergeTree
ORDER BY year
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
