-- Fuel shortages at French filling stations: when a station ran out of a fuel, and when it came back.
--
-- One row per shortage per yearly archive. A shortage that spans years is listed in every year's
-- file it overlaps - an LPG pump withdrawn in 2017 and never replaced appears in each file since -
-- so the year column must be filtered, or rows deduplicated on (station_id, fuel_id, start), to
-- count shortages:
--
--     SELECT toStartOfWeek(start) AS week, count() AS shortages
--     FROM datasets.fr_fuel_prices_outages
--     WHERE year = 2022 AND toYear(start) = 2022 AND kind != 'definitive'
--     GROUP BY week ORDER BY week
--
-- The October 2022 refinery strikes are the tallest peak in the record. `kind` exists only from
-- 2017: 'temporaire' is a shortage, 'definitive' a fuel the station has stopped selling. An empty
-- `end` means the shortage was still open when the file was written. 3,319 rows start before
-- the archive does (2007) - 2,295 on 1970-01-01, a handful in the years 16 and 216 - which is
-- what the stations' systems sent; they are kept as published.
--
-- Ministère de l'Économie, prix-carburants.gouv.fr, Licence Ouverte / Open Licence 2.0.
ATTACH TABLE datasets.fr_fuel_prices_outages UUID 'b5f1fd11-1766-5a02-925a-827955677b36'
(
    station_id UInt32,
    fuel LowCardinality(String),
    start DateTime64(0, 'Europe/Paris'),
    `end` Nullable(DateTime64(0, 'Europe/Paris')) COMMENT 'NULL while the shortage was still open',
    kind LowCardinality(String) COMMENT 'From 2017: temporaire or definitive; empty before',
    fuel_id UInt8,
    year UInt16 COMMENT 'The yearly archive the row came from'
)
ENGINE = MergeTree
ORDER BY (station_id, fuel, start, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
