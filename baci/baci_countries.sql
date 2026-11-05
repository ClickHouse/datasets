-- The exporters and importers: numeric code to name and ISO codes.
--
-- BACI keys countries by UN M49 numeric code - 156 is China, 842 the United States - and not by
-- ISO alpha-3, so every readable query joins this table. The ISO columns are here to join onward
-- to anything else in this collection: world_bank_wdi uses alpha-3.
--
--     SELECT c.country_name, round(sum(b.value) / 1e6) AS exports_billion_usd
--     FROM datasets.baci AS b
--     INNER JOIN datasets.baci_countries AS c ON c.country_code = b.exporter
--     WHERE b.year = 2023 GROUP BY c.country_name ORDER BY exports_billion_usd DESC LIMIT 15
--
-- Not every code is an M49 country. CEPII adds codes for territories that M49 folds into their
-- metropolitan state but that file customs returns of their own, and keeps historical reporters
-- that no longer exist - Czechoslovakia, Serbia and Montenegro, the Netherlands Antilles - which
-- is correct for a panel starting in 1995 and surprising if you expect a current country list.
-- Those have no ISO code, so country_iso3 is empty rather than wrong.
ATTACH TABLE datasets.baci_countries UUID 'da735eb5-b0e4-5202-a11e-cb7fd63d69d4'
(
    country_code UInt16,                        -- joins baci.exporter and baci.importer
    country_name String,
    country_iso2 LowCardinality(String),        -- empty for historical and aggregate reporters
    country_iso3 LowCardinality(String)         -- joins world_bank_wdi.country_code
)
ENGINE = MergeTree
-- No PARTITION BY. ~240 rows.
ORDER BY country_code
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
