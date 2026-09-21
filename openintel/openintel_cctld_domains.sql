-- The domain names registered under a ccTLD, as OpenINTEL's ccTLD lists record them. One row is one
-- name on one day, so the table is a registration history: when a name appears and when it stops
-- appearing bracket its life in the zone. The lists are assembled from Certificate Transparency and
-- other public sources, so they are a large sample of each TLD rather than the zone itself.
ATTACH TABLE datasets.openintel_cctld_domains UUID '99b8b86d-3506-5d84-af8c-2c0c12dfb74f'
(
    tld LowCardinality(String),              -- 'nl', 'de', 'br', ... - about 250 of them
    date Date,                               -- the day of the list
    domain String                            -- the name, including the TLD
)
ENGINE = MergeTree
-- No PARTITION BY: a TLD-month was 607 partitions holding a million rows each, and several of the
-- TLDs have six. The sort key does the pruning instead.
ORDER BY (tld, domain, date)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
