-- 10,713 publishers, with the corporate lineage that says who owns whom.
ATTACH TABLE datasets.openalex_publishers UUID '2222a313-6bc0-54b5-811e-cd4d92d3bb8f'
(
    id UInt64,                                  -- P-number
    display_name String,
    alternate_titles Array(String),
    country_codes Array(LowCardinality(String)),
    hierarchy_level UInt8,                      -- 0 is a parent; an imprint is 1 or 2
    lineage Array(UInt64),                      -- this publisher and its parents
    works_count UInt32,
    cited_by_count UInt64,
    h_index UInt32,
    updated_date Date
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
