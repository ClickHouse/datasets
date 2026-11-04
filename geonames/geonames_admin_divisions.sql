-- The names of the first- and second-order administrative divisions.
--
-- geonames carries admin1_code = '06' and admin2_code = '101', which are only unique inside
-- their parent. This table is keyed by the composite code the source itself uses - 'AD.06' for
-- a region, 'AE.01.101' for a district - so a join from geonames has to build the same string:
--
--     SELECT g.name, a1.name AS region, a2.name AS district
--     FROM datasets.geonames AS g
--     LEFT JOIN datasets.geonames_admin_divisions AS a1
--       ON a1.level = 1 AND a1.code = concat(g.country_code, '.', g.admin1_code)
--     LEFT JOIN datasets.geonames_admin_divisions AS a2
--       ON a2.level = 2 AND a2.code = concat(g.country_code, '.', g.admin1_code, '.', g.admin2_code)
--     WHERE g.geonameid = 2643743
--
-- Joining on admin1_code alone matches every country's division 06 simultaneously, which is the
-- mistake this table's shape exists to make visible. The parts are also stored separately so the
-- join can be written either way.
--
-- Two levels in one table rather than two tables of 3,865 and 47,641 rows, with `level` saying
-- which. admin2_code is empty on the level-1 rows.
ATTACH TABLE datasets.geonames_admin_divisions UUID 'b12db53a-e4ea-5584-bae5-c2700fa11503'
(
    level UInt8,                                -- 1 or 2
    code String,                                -- 'AD.06' or 'AE.01.101'; the source's own key
    country_code LowCardinality(String),
    admin1_code LowCardinality(String),
    admin2_code String,                         -- empty when level = 1
    name String,
    ascii_name String,
    geonameid UInt32                            -- the division's own row in geonames
)
ENGINE = MergeTree
-- No PARTITION BY. 51,000 rows.
ORDER BY (level, code)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
