-- The 413 weather stations of the One Billion Row Challenge, with the mean temperature each one's
-- measurements are drawn around.
--
-- This is the input to the generator, not a by-product of it: CreateMeasurements.java carries these
-- 413 (name, mean) pairs hard-coded, picks one uniformly at random for every row, and draws a
-- Gaussian around its mean with a standard deviation of 10. Keeping the list as a table is what
-- makes the billion rows reproducible and checkable - the monitor compares the generated per-station
-- means against this column, which is the one assertion that would catch a generator gone wrong.
--
-- Station names are in their own scripts and include diacritics, CJK and Cyrillic: Abéché, Ürümqi,
-- Nakhon Ratchasima, Yakutsk. That is deliberate in the challenge - a parser that assumes ASCII is
-- part of what it is testing - and it survives into this table.
--
-- Provenance: adapted by the 1BRC project from https://simplemaps.com/data/world-cities, which is
-- CC BY 4.0.
ATTACH TABLE datasets.one_billion_row_challenge_stations UUID 'a9f96e06-4e36-57bd-b994-4f3205705c63'
(
    station String,
    mean_temperature Decimal32(1)               -- degrees Celsius; -14.4 to 30.5 across the 413
)
ENGINE = MergeTree
ORDER BY station
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
