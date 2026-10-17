-- The 4,516 topics works are classified into, with the three levels above each one.
--
-- OpenAlex replaced its old Wikidata-derived `concepts` with this hierarchy in 2024: every work
-- gets a primary topic, and a topic sits in a subfield, a field and a domain. Four levels, 4,516
-- leaves, 26 fields, 4 domains - small enough to join to anything.
ATTACH TABLE datasets.openalex_topics UUID '253309c0-ba86-5975-af03-62b7c2b81e50'
(
    id UInt32,                                  -- T-number
    display_name String,
    description String,
    keywords Array(String),
    subfield_id UInt32,
    subfield_name LowCardinality(String),
    field_id UInt32,
    field_name LowCardinality(String),
    domain_id UInt32,
    domain_name LowCardinality(String),         -- Physical Sciences, Life Sciences, Health Sciences, Social Sciences
    works_count UInt32,
    cited_by_count UInt64,
    updated_date Date
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
