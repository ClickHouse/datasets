-- The HS6 product nomenclature: 5,022 codes and what they mean.
--
-- "Horses: live, pure-bred breeding animals" is 010111. The first two digits are the chapter
-- (01, live animals), the first four the heading, all six the subheading - which is the finest
-- level that is internationally agreed. Anything more detailed is national and not comparable,
-- which is why BACI stops here.
--
--     -- The chapter breakdown of a country's exports.
--     SELECT substring(b.product, 1, 2) AS chapter, round(sum(b.value) / 1e6) AS billion_usd
--     FROM datasets.baci AS b WHERE b.year = 2023 AND b.exporter = 76
--     GROUP BY chapter ORDER BY billion_usd DESC LIMIT 10
--
-- Keyed by (hs, product) because the code 010111 means different things in different revisions
-- of the Harmonized System, and the point of keeping the revision on every row is that the two
-- never get confused.
ATTACH TABLE datasets.baci_products UUID 'de4d2ad1-fe05-530f-b35f-6a5ee15b4aad'
(
    hs LowCardinality(String),                  -- 'HS92'
    product LowCardinality(String),             -- six characters, leading zeros intact
    description String
)
ENGINE = MergeTree
-- No PARTITION BY. ~5,000 rows.
ORDER BY (hs, product)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
