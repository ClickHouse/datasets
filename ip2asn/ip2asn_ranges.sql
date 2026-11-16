-- Address range to AS number, from iptoasn.com, one snapshot a day.
--
-- Three datasets in this collection answer "which AS has this address", and they are not
-- interchangeable. datasets.bgp_ribs is the raw truth with every peer's view and the whole path.
-- datasets.caida_prefix2as is that reduced to one row per prefix per day. This is the convenience
-- form: contiguous ranges rather than CIDR prefixes, with the AS's name and country attached, so a
-- lookup is one range comparison and no join.
--
-- Ranges are contiguous and cover the whole address space, including the parts that are not
-- routed - those rows carry asn = 0 and description 'Not routed', which is information rather than
-- a gap, and is why 'country' is 'None' rather than empty on them.
--
-- There is no history to load: iptoasn publishes only the current file. The table accumulates one
-- snapshot a day from the day it was first run.
ATTACH TABLE datasets.ip2asn_ranges UUID 'b2704810-ffb2-5437-87f7-39efce6c0a5f'
(
    range_start IPv6,                           -- IPv4 as ::ffff:a.b.c.d
    range_end IPv6,                             -- inclusive
    snapshot_date Date,
    asn UInt32,                                 -- 0 where the range is not routed
    country LowCardinality(String),             -- 'None' on unrouted ranges
    description String,                         -- the AS name as iptoasn renders it

    -- Full-text search over `description`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(description, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX description_text(description) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(description)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (range_start, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
