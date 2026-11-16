-- FAOSTAT: what the world grows, eats, trades, fertilises, emits and spends on agriculture.
--
-- The Food and Agriculture Organization's whole statistical database - 69 domains, 171 million
-- observations, about 245 countries and territories, from 1961 to last year. Crop and livestock
-- production, food balances, trade matrices between every pair of countries, prices, land use,
-- fertiliser and pesticide use, greenhouse gas emissions from agriculture, forestry, fisheries,
-- employment, investment, food security and the cost of a healthy diet.
--
--     -- World wheat production since 1961, in tonnes.
--     SELECT year, value FROM datasets.faostat_observations
--     WHERE dataset = 'QCL' AND area = 'World' AND item = 'Wheat'
--       AND element = 'Production' ORDER BY year
--
-- The names are in every row, not in a lookup table. FAOSTAT's "normalized" files carry both the
-- code and the label for each dimension, so `area`, `item` and `element` are readable without a
-- join - which is why there is no codes table here. They are LowCardinality, so the repetition
-- costs almost nothing.
--
-- **An area can be an aggregate.** 'World', 'Africa', 'European Union (27)' and 'Net Food
-- Importing Developing Countries' sit in the same column as Belgium, and summing `value` across
-- every area counts most of the planet several times. FAO's aggregate area codes are >= 5000 and
-- country codes are below it, which is the first filter - and these are strings, so compare
-- `toUInt32OrZero(area_code)` rather than `area_code < '5000'`.
--
-- That is not enough, and the exception is big. **Area code 351, 'China', is an aggregate** of
-- 41 'China, mainland', 96 Hong Kong, 128 Macao and 214 Taiwan, and its code is below 5000,
-- sitting among the countries. For wheat in 2022 that is 137.7 million tonnes counted twice -
-- exactly the gap between summing every sub-5000 area and FAO's own World figure. See
-- queries/04_the_aggregate_trap.sql, which prints all four numbers.
--
-- **An element is not a unit.** One item has many elements - area harvested, yield, production -
-- in different units in the same column. Filtering on `item` alone and summing gives hectares
-- plus tonnes plus hectograms per hectare. Always filter `element`, and read `unit`.
ATTACH TABLE datasets.faostat_observations UUID '8e913331-c3c3-5755-b800-7c49d6898310'
(
    -- The domain code: 'QCL' crops and livestock production, 'TM' the detailed trade matrix,
    -- 'FBS' food balances, 'GT' emissions totals, 'CP' consumer price indices. Joins
    -- faostat_datasets.
    dataset LowCardinality(String),
    -- The reporting country, region or aggregate, and FAO's own numeric code for it. **Empty on
    -- 45% of this table**, which is not a gap: the detailed trade matrix is 52 million rows
    -- reporting a pair of countries rather than one, and the development-flows domain another
    -- 13 million. Both put their countries in `dims` instead.
    area_code LowCardinality(String),
    area LowCardinality(String),
    -- What is being measured about: a crop, an animal, a commodity, a fertiliser, a gas. Empty
    -- in the domains whose subject is an indicator rather than a thing.
    item_code LowCardinality(String),
    item String,
    -- What is being measured: 'Production', 'Area harvested', 'Yield', 'Import quantity',
    -- 'Emissions (CO2eq)'. This is the column that decides what the number means.
    element_code LowCardinality(String),
    element LowCardinality(String),
    year UInt16,
    unit LowCardinality(String),                -- 't', 'ha', 'kg/ha', '1000 No', 'USD'
    value Nullable(Float64),
    -- FAO's flag: 'A' official figure, 'E' estimated value, 'I' imputed, 'M' missing, 'X'
    -- figure from international organizations. 'A' is a government's own submission.
    flag LowCardinality(String),
    note String,
    -- Everything else the domain carries, under the source's own column names: 'Reporter
    -- Countries' and 'Partner Countries' in the trade matrices, 'Months', 'Source', 'Sex',
    -- 'Indicator', 'Survey', 'Donor'. The trade matrices put nothing in `area` and both
    -- countries here, which is faithful to the file.
    dims Map(LowCardinality(String), String),

    -- Full-text search over `note`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(note, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX note_text(note) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(note)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (dataset, area_code, item_code, element_code, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
