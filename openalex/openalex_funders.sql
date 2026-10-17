-- 41,799 funding bodies, keyed to ROR and Crossref's funder registry where both exist.
ATTACH TABLE datasets.openalex_funders UUID 'be32b4a9-9c3e-550b-9bae-b10258fbcf16'
(
    id UInt64,                                  -- F-number
    display_name String,
    alternate_titles Array(String),
    country_code LowCardinality(String),
    ror String,
    crossref_id String,                         -- Crossref Funder ID, joins datasets.crossref_works
    awards_count UInt32,                        -- grants OpenAlex has linked to this funder
    works_count UInt32,
    cited_by_count UInt64,
    h_index UInt32,
    updated_date Date
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
