-- The RUM Archive's page-load beacons: real browsers reporting what they actually
-- experienced, aggregated into buckets. ~200 million page loads a day from Akamai mPulse since
-- October 2021, and ~4.5 billion a day from Cloudflare since September 2026.
--
-- This is the other half of the web-performance picture next to `crux`. CrUX is Chrome only and
-- monthly, keyed by origin; the RUM Archive is every browser that runs the vendor's script,
-- daily, and keyed by a bucket of dimensions rather than by site - the public feeds are
-- aggregated precisely so that no individual site is identifiable.
--
-- A row is not a page load. It is a count of page loads that shared every dimension on that day,
-- with the distribution of each metric attached. `beacons` is how many.
ATTACH TABLE datasets.rum_archive_page_loads UUID '3e770df2-57d0-5035-98fc-9555ded28c21'
(
    -- Which upstream table this row came from. The RUM Archive publishes several
    -- *different aggregations* of the same beacons, and they are stacked here rather
    -- than in five tables. Summing across feeds double-counts: always filter on it.
    -- Named `feed` because the data has its own SOURCE column meaning the RUM vendor.
    feed LowCardinality(String),
    -- Dimensions: one row is one bucket of page loads sharing all of these.
    asnum LowCardinality(String),
    beacons UInt64,
    beacontype LowCardinality(String),
    country LowCardinality(String),
    date Date,
    devicemodel LowCardinality(String),
    devicetype LowCardinality(String),
    industry LowCardinality(String),
    ipversion LowCardinality(String),
    landingpage Nullable(Bool),
    navigationtype LowCardinality(String),
    os LowCardinality(String),
    osversion LowCardinality(String),
    protocol LowCardinality(String),
    site LowCardinality(String),
    source LowCardinality(String),
    useragentengine LowCardinality(String),
    useragentengineversion LowCardinality(String),
    useragentfamily LowCardinality(String),
    useragentversion LowCardinality(String),
    visibilitystate LowCardinality(String),
    -- Metrics. Each comes as four columns: the mean, the number of beacons that
    -- reported it, a compact string-encoded histogram, and the sum of natural logs
    -- (which is how you recover a geometric mean across buckets). Null where the
    -- upstream table does not have that metric at all - the Akamai feed has 81 of
    -- these columns and the Cloudflare one 116, and this table is the union.
    clsavg Nullable(Float64),
    clscount Nullable(UInt64),
    clshistogram String,
    clssumln Nullable(Float64),
    dnsavg Nullable(Float64),
    dnscount Nullable(UInt64),
    dnshistogram String,
    dnssumln Nullable(Float64),
    fcpavg Nullable(Float64),
    fcpcount Nullable(UInt64),
    fcphistogram String,
    fcpsumln Nullable(Float64),
    fidavg Nullable(Float64),
    fidcount Nullable(UInt64),
    fidhistogram String,
    fidsumln Nullable(Float64),
    inpavg Nullable(Float64),
    inpcount Nullable(UInt64),
    inphistogram String,
    inpinputdelayavg Nullable(Float64),
    inpinputdelaycount Nullable(UInt64),
    inpinputdelayhistogram String,
    inpinputdelaysumln Nullable(Float64),
    inppresentationdelayavg Nullable(Float64),
    inppresentationdelaycount Nullable(UInt64),
    inppresentationdelayhistogram String,
    inppresentationdelaysumln Nullable(Float64),
    inpprocessingdurationavg Nullable(Float64),
    inpprocessingdurationcount Nullable(UInt64),
    inpprocessingdurationhistogram String,
    inpprocessingdurationsumln Nullable(Float64),
    inpsumln Nullable(Float64),
    interimresponseavg Nullable(Float64),
    interimresponsecount Nullable(UInt64),
    interimresponsehistogram String,
    interimresponsesumln Nullable(Float64),
    lcpavg Nullable(Float64),
    lcpcount Nullable(UInt64),
    lcphistogram String,
    lcploaddelayavg Nullable(Float64),
    lcploaddelaycount Nullable(UInt64),
    lcploaddelayhistogram String,
    lcploaddelaysumln Nullable(Float64),
    lcploadtimeavg Nullable(Float64),
    lcploadtimecount Nullable(UInt64),
    lcploadtimehistogram String,
    lcploadtimesumln Nullable(Float64),
    lcprenderdelayavg Nullable(Float64),
    lcprenderdelaycount Nullable(UInt64),
    lcprenderdelayhistogram String,
    lcprenderdelaysumln Nullable(Float64),
    lcpsumln Nullable(Float64),
    pltavg Nullable(Float64),
    pltcount Nullable(UInt64),
    plthistogram String,
    pltsumln Nullable(Float64),
    rageclicksavg Nullable(Float64),
    rageclickscount Nullable(UInt64),
    rageclickshistogram String,
    rageclickssumln Nullable(Float64),
    redirectavg Nullable(Float64),
    redirectcount Nullable(UInt64),
    redirecthistogram String,
    redirectsumln Nullable(Float64),
    rttavg Nullable(Float64),
    rttcount Nullable(UInt64),
    rtthistogram String,
    rttsumln Nullable(Float64),
    tbtavg Nullable(Float64),
    tbtcount Nullable(UInt64),
    tbthistogram String,
    tbtsumln Nullable(Float64),
    tcpavg Nullable(Float64),
    tcpcount Nullable(UInt64),
    tcphistogram String,
    tcpsumln Nullable(Float64),
    tlsavg Nullable(Float64),
    tlscount Nullable(UInt64),
    tlshistogram String,
    tlssumln Nullable(Float64),
    transfersizeavg Nullable(Float64),
    transfersizecount Nullable(UInt64),
    transfersizehistogram String,
    transfersizesumln Nullable(Float64),
    ttfbavg Nullable(Float64),
    ttfbcount Nullable(UInt64),
    ttfbhistogram String,
    ttfbsumln Nullable(Float64),
    ttiavg Nullable(Float64),
    tticount Nullable(UInt64),
    ttihistogram String,
    ttisumln Nullable(Float64),
    unoavg Nullable(Float64),
    unocount Nullable(UInt64),
    unohistogram String,
    unosumln Nullable(Float64),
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
ORDER BY (feed, date, source, country, devicetype, useragentfamily, os, beacontype)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
