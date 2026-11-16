-- Seventeen million companies, as they looked at the end of 2023: name, domain, industry, headcount
-- band, legal type, founding year and where the head office is. The 'handle' is the tail of the
-- company's LinkedIn URL, which is also where most of the rest of the row came from.
ATTACH TABLE datasets.companies UUID '8e3d4d94-7701-5c8f-84e8-4f046bfde0e5'
(
    handle String,                        -- 'company/clickhouse', the tail of the LinkedIn URL
    name String,
    website String,                       -- a bare domain, and not always a reachable one
    industry LowCardinality(String),      -- LinkedIn's own taxonomy
    size LowCardinality(String),          -- a headcount band: '1-10', '11-50', ... '10K+'
    type LowCardinality(String),          -- 'Privately Held', 'Public Company', 'Nonprofit', ...
    founded UInt16,                       -- 0 where absent; a few are implausible
    city String,
    state String,
    country_code LowCardinality(String),  -- ISO 3166-1 alpha-2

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
ORDER BY (country_code, industry, handle)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
