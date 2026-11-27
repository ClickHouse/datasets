-- Closures of French filling stations, temporary or for good, as the yearly archives record them.
--
-- `kind` is T for a temporary closure and D for a definitive one. Like the shortages, a closure is
-- repeated in every yearly file it overlaps, so filter on `year` or deduplicate on
-- (station_id, start) before counting. An empty `end` means the closure was still in force when
-- the file was written.
--
-- Ministère de l'Économie, prix-carburants.gouv.fr, Licence Ouverte / Open Licence 2.0.
ATTACH TABLE datasets.fr_fuel_prices_closures UUID 'c11c37aa-7fe2-5d77-8b0e-6e5fdf7ac757'
(
    station_id UInt32,
    kind LowCardinality(String) COMMENT 'T: temporary, D: definitive',
    start DateTime64(0, 'Europe/Paris'),
    `end` Nullable(DateTime64(0, 'Europe/Paris')) COMMENT 'NULL while still closed',
    year UInt16 COMMENT 'The yearly archive the row came from'
)
ENGINE = MergeTree
ORDER BY (station_id, start, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
