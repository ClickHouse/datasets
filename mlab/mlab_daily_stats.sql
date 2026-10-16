-- Measurement Lab's daily speed-test statistics: how fast the internet actually was, every day,
-- for every country, region and autonomous system that ran enough tests to measure.
--
-- M-Lab runs NDT, the speed test behind a great many "test my connection" buttons, and has kept
-- every result since 2009 - billions of them. Those raw results are only reachable through
-- BigQuery; what is published openly, as anonymous JSON on Google Cloud Storage, is this: the
-- daily distribution, aggregated four ways.
--
-- A row is one *bucket of one day's distribution* for one place or network, not one test. There
-- are eight buckets, in Mbit/s, spaced half a decade apart - 0, 1.78, 5.62, 17.8, 56.2, 178, 562,
-- 1778, 5623 - because speed distributions are log-normal and a linear histogram of them is
-- unreadable.
--
-- download_MED and the quartiles are the *whole day's* figures and are therefore repeated
-- identically on every bucket row of that day. Only *_samples_bucket and *_frac_bucket vary by
-- bucket; *_samples_day is the day's total. Averaging download_MED across bucket rows is
-- averaging the same number eight times, and summing *_samples_day is counting the day eight
-- times.
--
-- 'scope' says which aggregation a row belongs to, and mixing them double-counts: a test in
-- Austin is in the 'asn' rows for its ISP, the 'city' rows for Austin, the 'region' rows for
-- Texas, the 'country' rows for the US, the 'continent' rows for North America, *and* in each of
-- the four cross-product scopes that pair a geography with that ISP. The bucket is a full cross
-- product and the '*_asn' scopes are two thirds of it.
ATTACH TABLE datasets.mlab_daily_stats UUID '0dd14d90-2f61-59ba-840e-2baccb970835'
(
    scope LowCardinality(String),               -- continent, country, region, city, asn,
                                                -- country_asn, region_asn, city_asn
    scope_id LowCardinality(String),            -- 'NA', 'US', 'US-AK', 'US-AK/Juneau', '13335',
                                                -- 'US/13335', 'US-AK/Juneau/36907'
    date Date,
    bucket_min Float32,                         -- Mbit/s; eight buckets, half a decade apart
    bucket_max Float32,
    asn UInt32,                                 -- 0 on the geographic rows
    continent_code LowCardinality(String),
    country_code LowCardinality(String),
    region_code LowCardinality(String),         -- ISO 3166-2, e.g. 'US-AK'
    city String,
    download_MIN Float32,                       -- these seven are the whole day, not the bucket
    download_Q25 Float32,
    download_MED Float32,
    download_AVG Float32,
    download_Q75 Float32,
    download_MAX Float32,
    download_minRTT_MED Float32,                -- minimum round-trip time during the download, ms
    upload_MIN Float32,
    upload_Q25 Float32,
    upload_MED Float32,
    upload_AVG Float32,
    upload_Q75 Float32,
    upload_MAX Float32,
    upload_minRTT_MED Float32,
    dl_samples_bucket UInt32,                   -- tests in this bucket
    dl_samples_day UInt32,                      -- tests in the whole day, repeated per bucket
    dl_frac_bucket Float32,
    dl_LOG_AVG_rnd1 Float32,
    dl_LOG_AVG_rnd2 Float32,
    dl_minRTT_LOG_AVG_rnd1 Float32,
    dl_minRTT_LOG_AVG_rnd2 Float32,
    ul_samples_bucket UInt32,
    ul_samples_day UInt32,
    ul_frac_bucket Float32,
    ul_LOG_AVG_rnd1 Float32,
    ul_LOG_AVG_rnd2 Float32,
    ul_minRTT_LOG_AVG_rnd1 Float32,
    ul_minRTT_LOG_AVG_rnd2 Float32
)
ENGINE = MergeTree
ORDER BY (scope, scope_id, date, bucket_min)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
