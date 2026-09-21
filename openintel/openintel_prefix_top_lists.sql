-- A top list of BGP prefixes rather than of domains: each week, the prefixes that the popular domains
-- of the Web resolve into, weighted by how much of that popularity they carry. Two rankings are
-- published - 'ranked' weights a prefix by the rank of the domains pointing at it, 'presence' by how
-- many of them do.
ATTACH TABLE datasets.openintel_prefix_top_lists UUID '9d515195-51c4-594b-aec7-c7ae94d926ef'
(
    week_start Date,                         -- the lists cover a week at a time
    week_end Date,
    ranking LowCardinality(String),          -- 'ranked' or 'presence'
    prefix String,
    weight Float64,
    domains Array(String),                   -- the names that resolved into this prefix
    ips Array(String),                       -- and the addresses they resolved to
    ases Array(UInt32)                       -- the autonomous systems announcing the prefix
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages five to ten object operations a second, and partitioning bought nothing here
-- that the sort key does not: the sort key already starts with week_start
ORDER BY (week_start, ranking, prefix)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
