-- Third-party resource fetches, as the browser saw them: ~160 million a day since
-- 2023-10-15, aggregated the same way as the page loads.
--
-- This is what the page-load table cannot tell you - which third parties a page pulled in, and
-- how slow each one was for real users. Same bucketing rule: a row is a count of fetches that
-- shared every dimension on that day, not one fetch.
ATTACH TABLE datasets.rum_archive_resources UUID '3e9358ac-81b3-5908-88e0-eb5143f63e49'
(
    -- Dimensions: one row is one bucket of page loads sharing all of these.
    assettype String,
    beacontype LowCardinality(String),
    country LowCardinality(String),
    date Date,
    devicemodel LowCardinality(String),
    devicetype LowCardinality(String),
    fetches Nullable(UInt64),
    initiatortype String,
    os LowCardinality(String),
    osversion LowCardinality(String),
    protocol LowCardinality(String),
    site LowCardinality(String),
    source LowCardinality(String),
    url String,
    urlgroup String,
    useragentfamily LowCardinality(String),
    useragentversion LowCardinality(String),
    -- Metrics. Each comes as four columns: the mean, the number of beacons that
    -- reported it, a compact string-encoded histogram, and the sum of natural logs
    -- (which is how you recover a geometric mean across buckets). Null where the
    -- upstream table does not have that metric at all - the Akamai feed has 81 of
    -- these columns and the Cloudflare one 116, and this table is the union.
    cachedavg Nullable(Float64),
    cachedcount Nullable(UInt64),
    cachedhistogram String,
    cachedsumln Nullable(Float64),
    decodedsizeavg Nullable(Float64),
    decodedsizecount Nullable(UInt64),
    decodedsizehistogram String,
    decodedsizesumln Nullable(Float64),
    dnsavg Nullable(Float64),
    dnscount Nullable(UInt64),
    dnshistogram String,
    dnssumln Nullable(Float64),
    downloadavg Nullable(Float64),
    downloadcount Nullable(UInt64),
    downloadhistogram String,
    downloadsumln Nullable(Float64),
    encodedsizeavg Nullable(Float64),
    encodedsizecount Nullable(UInt64),
    encodedsizehistogram String,
    encodedsizesumln Nullable(Float64),
    redirectavg Nullable(Float64),
    redirectcount Nullable(UInt64),
    redirecthistogram String,
    redirectsumln Nullable(Float64),
    requestavg Nullable(Float64),
    requestcount Nullable(UInt64),
    requesthistogram String,
    requestsumln Nullable(Float64),
    responseavg Nullable(Float64),
    responsecount Nullable(UInt64),
    responsehistogram String,
    responsesumln Nullable(Float64),
    tcpavg Nullable(Float64),
    tcpcount Nullable(UInt64),
    tcphistogram String,
    tcpsumln Nullable(Float64),
    tlsavg Nullable(Float64),
    tlscount Nullable(UInt64),
    tlshistogram String,
    tlssumln Nullable(Float64),
    totalavg Nullable(Float64),
    totalcount Nullable(UInt64),
    totalhistogram String,
    totalsumln Nullable(Float64),
    transfersizeavg Nullable(Float64),
    transfersizecount Nullable(UInt64),
    transfersizehistogram String,
    transfersizesumln Nullable(Float64),
    ttfbavg Nullable(Float64),
    ttfbcount Nullable(UInt64),
    ttfbhistogram String,
    ttfbsumln Nullable(Float64),
    retrieved_at DateTime
)
-- Plain MergeTree, deliberately. ReplacingMergeTree collapses rows that share the whole sort
-- key, and no tractable prefix of these ~20 dimensions is unique: with the sort key below,
-- 3,386,590 loaded rows silently became 88,569 because buckets differing only in osversion or
-- devicemodel merged into one. Making the key unique would mean sorting on every dimension,
-- which is a worse table to query. Idempotency comes from the rum_archive_days ledger instead -
-- a day is loaded once, and a failed insert has its parts dropped by name - which is the same
-- arrangement census2012 and openintel use.
ENGINE = MergeTree
ORDER BY (date, source, country, devicetype, initiatortype)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
