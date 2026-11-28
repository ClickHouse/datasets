-- How central every host on the web is, in every release of Common Crawl's host-level web graph
-- since 2017: harmonic centrality and PageRank over the hyperlinks between hosts.
--
-- A release is built from three consecutive monthly crawls (the `release` name says which months)
-- and covers a few hundred million hosts. Rank 1 is the most central host; harmonic centrality is
-- what Common Crawl sorts by, and is much harder to game with link farms than PageRank.
--
--     SELECT release, harmonicc_pos, pr_pos FROM datasets.common_crawl_host_ranks
--     WHERE host_rev = 'com.clickhouse' ORDER BY release
--
-- `host_rev` is the host with its labels reversed (com.example.www), which is how Common Crawl
-- publishes it and what the sort key is on; `host` is the same name the right way round.
--
-- Common Crawl Foundation, https://commoncrawl.org/web-graphs - Common Crawl Terms of Use.
ATTACH TABLE datasets.common_crawl_host_ranks UUID 'd2af9a84-baa9-5796-b7b0-03a637be6193'
(
    host_rev String COMMENT 'Host name with its labels reversed, e.g. com.example.www',
    release LowCardinality(String) COMMENT 'Web graph release, e.g. cc-main-2026-sep-oct-nov',
    host String COMMENT 'Host name, e.g. www.example.com',
    harmonicc_pos UInt32 COMMENT 'Rank by harmonic centrality, 1 = most central',
    harmonicc_val Float64 COMMENT 'Harmonic centrality',
    pr_pos UInt32 COMMENT 'Rank by PageRank, 1 = highest',
    pr_val Float64 COMMENT 'PageRank'
)
ENGINE = MergeTree
ORDER BY (host_rev, release)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
