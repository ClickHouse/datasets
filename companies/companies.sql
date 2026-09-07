-- Seventeen million companies, as they looked at the end of 2023: name, domain, industry, headcount
-- band, legal type, founding year and where the head office is. The 'handle' is the tail of the
-- company's LinkedIn URL, which is also where most of the rest of the row came from.
ATTACH TABLE datasets.companies UUID '8e3d4d94-7701-5c8f-84e8-4f046bfde0e5'
(
    handle String,                        -- 'company/clickhouse', the tail of the LinkedIn URL
    name String,
    website String,                       -- a bare domain, and not always a reachable one
    industry LowCardinality(String),      -- LinkedIn's own taxonomy
    size LowCardinality(String),          -- a headcount band: '1-10', '11-50', ... '10001+'
    type LowCardinality(String),          -- 'Privately Held', 'Public Company', 'Nonprofit', ...
    founded UInt16,                       -- 0 where absent; a few are implausible
    city String,
    state String,
    country_code LowCardinality(String)   -- ISO 3166-1 alpha-2
)
ENGINE = MergeTree
ORDER BY (country_code, industry, handle)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
