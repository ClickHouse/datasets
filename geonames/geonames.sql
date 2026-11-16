-- GeoNames: 13.5 million named places on Earth, with coordinates.
--
-- Every country, every populated place, every mountain, stream, school, hotel and administrative
-- division that anyone has registered - the gazetteer that geocoders are built on. CC BY 4.0,
-- one tab-separated dump, no credentials.
--
--     -- The ten largest cities in Japan.
--     SELECT name, population, latitude, longitude FROM datasets.geonames
--     WHERE country_code = 'JP' AND feature_class = 'P' AND population > 0
--     ORDER BY population DESC LIMIT 10
--
-- Population is 0 for 96% of places and that means "not recorded". It is not Nullable in the
-- source and never empty - GeoNames writes 0 - so `AVG(population)` over a country returns
-- something close to zero, `WHERE population < 1000` returns thirteen million rows, and "the
-- smallest towns" are the ones nobody has counted. Only 78,253 of 13.5 million carry a figure.
-- Every query that means it filters `population > 0`.
--
-- The admin codes are not keys on their own. admin1_code is '06', admin2_code is '101' - they
-- are only unique within their parent. geonames_admin_divisions is keyed by the composite the
-- source uses, 'AD.06' and 'AE.01.101', so the join is:
--
--     SELECT g.name, a.name AS region FROM datasets.geonames AS g
--     LEFT JOIN datasets.geonames_admin_divisions AS a
--       ON a.code = concat(g.country_code, '.', g.admin1_code) AND a.level = 1
--     WHERE g.geonameid = 1850147
--
-- Joining on admin1_code alone silently matches every country's region 06 at once.
--
-- elevation IS USUALLY ABSENT AND dem IS ALWAYS PRESENT. elevation is a surveyed figure and 95%
-- of places have none, so it is Nullable. dem is sampled from SRTM/ASTER and is filled in for
-- everything, with -9999 standing for sea or no data - which is a value, and will skew a
-- min(dem) unless excluded.
ATTACH TABLE datasets.geonames UUID '26a46170-0135-52f1-bf1d-f6209f46a2bd'
(
    geonameid UInt32,                           -- the stable id; joins the other tables here
    name String,                                -- in the local script: 'Москва', '東京'
    ascii_name String,                          -- transliterated: 'Moscow', 'Tokyo'
    -- A comma-joined copy of some of this place's alternate names. GeoNames describes this
    -- column as not stable and it is truncated; geonames_alternate_names is authoritative and
    -- has the language of each one. Kept because it is a cheap preview, not because it is good.
    alternate_names String,
    latitude Float64,
    longitude Float64,
    -- A=country/region, H=water, L=parks/area, P=populated place, R=road, S=spot/building,
    -- T=mountain/rock, U=undersea, V=forest. Joins geonames_feature_codes with feature_code.
    feature_class LowCardinality(String),
    feature_code LowCardinality(String),        -- 'PPL', 'ADM1', 'PK', 'STM', ...
    country_code LowCardinality(String),        -- ISO 3166-1 alpha-2; joins geonames_countries
    cc2 String,                                 -- other countries claiming it, comma-separated
    admin1_code LowCardinality(String),         -- see above: not a key without country_code
    admin2_code String,
    admin3_code String,
    admin4_code String,
    population UInt64,                          -- 0 means NOT RECORDED. See above.
    elevation Nullable(Int32),                  -- metres, surveyed; absent for 95% of places
    dem Int32,                                  -- metres, from a digital elevation model; -9999 = none
    timezone LowCardinality(String),            -- IANA name
    modification_date Date,
    -- 13.5 million names is small enough to scan, but a bloom filter turns "what is this place
    -- called" from a read of the whole name column into a handful of granules, and name lookup
    -- is the single most common thing anyone does with a gazetteer.
    INDEX name_bf name TYPE bloom_filter(0.01) GRANULARITY 4,
    INDEX ascii_name_bf ascii_name TYPE bloom_filter(0.01) GRANULARITY 4,

    -- Full-text search over `name`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(name, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX name_text(name) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(name)) GRANULARITY 1
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
-- Country first, then what kind of thing it is: "the populated places in France", "the airports
-- in Brazil" is the shape of most questions here, and it groups a country's places together on
-- disk, which is also how they are read.
ORDER BY (country_code, feature_class, feature_code, geonameid)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
