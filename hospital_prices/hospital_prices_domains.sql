-- Every website we asked for a cms-hpt.txt, per run, and what it answered.
--
-- The list of websites is the union of two public lists of hospital sites (see the README) and
-- every hospital or file host this dataset has itself seen before. A domain with status 200 and
-- entries = 0 answered with something that is not a cms-hpt.txt - most often the site's own
-- 404 page served as 200.
ATTACH TABLE datasets.hospital_prices_domains UUID '1bba5d7c-f355-5b04-a33a-0f1196785e98'
(
    run_date Date,
    domain String COMMENT 'The host asked',
    final_url String COMMENT 'Where the request ended after redirects',
    http_status UInt16 COMMENT '0 when there was no HTTP answer at all',
    error String,
    entries UInt16 COMMENT 'Locations listed',
    content String COMMENT 'The cms-hpt.txt as served, when it was one'
)
ENGINE = MergeTree
ORDER BY (run_date, domain)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
