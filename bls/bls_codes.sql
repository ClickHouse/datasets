-- The code tables. Every dimension of every survey, flattened into one place.
--
-- A BLS series identifier is a concatenation of codes and nothing in it is readable: the CPI's
-- area 0300 is the South, item SEHF01 is electricity, JOLTS data element JO is job openings. Each
-- survey publishes a small mapping file per dimension - `cu.area`, `cu.item`, `jt.dataelement` -
-- and this table is all of them, about 180 thousand rows across sixty dimensions.
--
--     SELECT code, name FROM datasets.bls_codes
--     WHERE survey = 'cu' AND dimension = 'area' ORDER BY code
--
-- `dimension` is the file's own suffix, so it matches the `attrs` key in bls_series with `_code`
-- removed - `attrs['area_code']` resolves against `dimension = 'area'`. The exceptions are the
-- handful of dimensions whose source column is not named after the file (`seasonal`, `footnote`,
-- `period`), where the key and the dimension are the same word.
--
-- The same dimension means different things in different surveys. `industry` in the injury
-- surveys is a BLS case-characteristic hierarchy; in the employment surveys it is NAICS. Always
-- join on `survey` as well as `dimension`, or the CPI will borrow the producer price index's
-- idea of an item.
ATTACH TABLE datasets.bls_codes UUID 'b6a5d097-ec84-56b2-96cb-08fa7660a288'
(
    survey LowCardinality(String),
    -- 'area', 'item', 'industry', 'occupation', 'seasonal', 'footnote', 'period', 'datatype',
    -- and about fifty more. The suffix of the mapping file it came from.
    dimension LowCardinality(String),
    code String,                                -- as it appears inside series_id and in attrs
    name String,                                -- what it means
    -- The rest of the mapping file's columns, which vary by dimension. `display_level` and
    -- `sort_sequence` describe where the code sits in the survey's own published hierarchy -
    -- level 0 is a top-level aggregate - and `selectable` is 'T' for the codes BLS exposes in its
    -- own data tool. They are how to pull out "the major groups" without hand-listing them.
    attrs Map(LowCardinality(String), String)
)
ENGINE = MergeTree
ORDER BY (survey, dimension, code)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
