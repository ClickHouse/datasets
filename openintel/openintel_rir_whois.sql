-- The RIRs' inetnum/inet6num objects, hourly: who an address range is registered to, when it was
-- created and last changed. The other half of rir-data.org, and the thing you join to when you want
-- to know whose network an address belongs to at a point in the past.
ATTACH TABLE datasets.openintel_rir_whois UUID 'daf43b04-62b6-578c-abf4-3c38d985d05b'
(
    date Date,                               -- the day of the snapshot file, from its path
    time DateTime,                           -- the snapshot this object was seen in
    rir LowCardinality(String),              -- the registry the object came from
    serial Int64,                            -- the registry's own serial for the object
    af UInt8,
    start_address String,
    end_address String,
    prefixes Array(String),
    netname String,
    descr String,
    country LowCardinality(String),          -- as registered, which is not where the addresses are used
    status LowCardinality(String),           -- 'ALLOCATED PA', 'ASSIGNED PI', ...
    maintainer String,                       -- the mnt-by attribute
    created DateTime,
    last_modified DateTime,
    use_route Bool,

    -- Full-text search over `descr`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(descr, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX descr_text(descr) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(descr)) GRANULARITY 1
)
ENGINE = MergeTree
-- No PARTITION BY; `date` - the day of the snapshot file, which is not always the month the records
-- inside it claim - leads the sort key instead, because these tables are read as "the registry as it
-- stood on this day".
ORDER BY (date, start_address, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
