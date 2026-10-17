-- 143 thousand institutions, keyed to ROR - the Research Organization Registry, which is the
-- closest thing to a canonical id for a university or a lab.
--
-- `lineage` is the chain of parents: a hospital inside a university system carries both. Filtering
-- on `has(lineage, x)` rather than `id = x` is how you get a whole system's output.
ATTACH TABLE datasets.openalex_institutions UUID '52e187d0-12ad-5e67-93c4-5932fcfe86bc'
(
    id UInt64,                                  -- I-number
    ror String,                                 -- bare ROR id
    display_name String,
    type LowCardinality(String),                -- education, healthcare, company, government, …
    country_code LowCardinality(String),
    lineage Array(UInt64),                      -- this institution and its parents
    latitude Float32,
    longitude Float32,
    city String,
    region String,
    works_count UInt32,
    cited_by_count UInt64,
    h_index UInt32,
    homepage_url String,
    updated_date Date
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
