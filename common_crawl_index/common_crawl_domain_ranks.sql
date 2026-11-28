-- How central every registered domain on the web is, in every release of Common Crawl's
-- domain-level web graph since 2017: harmonic centrality and PageRank over the hyperlinks
-- between domains, and how many hosts of the domain the graph saw.
--
-- A release is built from three consecutive monthly crawls and covers 90-150 million domains.
-- This is the ranking Common Crawl itself recommends as a "top sites" list: unlike a traffic
-- panel it is reproducible from public data.
--
--     SELECT release, harmonicc_pos, n_hosts FROM datasets.common_crawl_domain_ranks
--     WHERE domain_rev = 'com.clickhouse' ORDER BY release
--
-- `n_hosts` is NULL in the 2017 releases, which did not publish it.
--
-- Common Crawl Foundation, https://commoncrawl.org/web-graphs - Common Crawl Terms of Use.
ATTACH TABLE datasets.common_crawl_domain_ranks UUID 'bb9e7cd7-4837-54c5-bc52-91a9cd49db11'
(
    domain_rev String COMMENT 'Registered domain with its labels reversed, e.g. com.example',
    release LowCardinality(String) COMMENT 'Web graph release, e.g. cc-main-2026-sep-oct-nov',
    domain String COMMENT 'Registered domain, e.g. example.com',
    harmonicc_pos UInt32 COMMENT 'Rank by harmonic centrality, 1 = most central',
    harmonicc_val Float64 COMMENT 'Harmonic centrality',
    pr_pos UInt32 COMMENT 'Rank by PageRank, 1 = highest',
    pr_val Float64 COMMENT 'PageRank',
    n_hosts Nullable(UInt32) COMMENT 'Hosts of the domain in the graph; NULL in the 2017 releases'
)
ENGINE = MergeTree
ORDER BY (domain_rev, release)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
