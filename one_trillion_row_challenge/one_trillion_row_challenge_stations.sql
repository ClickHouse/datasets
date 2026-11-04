-- The 413 weather stations of the One Trillion Row Challenge, with the mean temperature each one's
-- measurements are drawn around.
--
-- The same 413 stations as the billion-row challenge, because 1TRC is 1BRC at a thousand times the
-- scale: Coiled describe their dataset as "a random sample of weather stations and normally
-- distributed temperatures" from the same lookup table. Keeping the list as a table is what makes
-- the trillion rows reproducible and checkable - the monitor compares the generated per-station
-- means against this column, which is the one assertion that would catch a generator gone wrong.
--
-- Station names are in their own scripts and include diacritics, CJK and Cyrillic: Abéché, Ürümqi,
-- Nakhon Ratchasima, Yakutsk. That is deliberate in the challenge - a parser that assumes ASCII is
-- part of what it is testing - and it survives into this table.
--
-- Provenance: adapted by the 1BRC project from https://simplemaps.com/data/world-cities, which is
-- CC BY 4.0.
ATTACH TABLE datasets.one_trillion_row_challenge_stations UUID 'e6638170-2fcb-5c7c-8ed8-2615aa61c31d'
(
    station String,
    mean_temperature Decimal32(1)               -- degrees Celsius; -14.4 to 30.5 across the 413
)
ENGINE = MergeTree
ORDER BY station
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
