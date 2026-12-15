-- The hours in which ClickGems' ingestion loaded a CDN log file more than once, and how many rows
-- that put into its `rubygems.downloads` which are not here.
--
-- Fastly delivers each hour of RubyGems.org's logs as a handful of files, each a random share of
-- the hour's requests across every gem and datacenter. Now and then one of them was ingested two,
-- seven or fifteen times, so every line of it appears that many times over. factor is that number;
-- rows_removed is how many surplus copies were dropped from the hour, summed over every gem.
-- Detection and the rule used to undo it are in README.md ("Replayed log files").
ATTACH TABLE datasets.clickgems_downloads_replays UUID 'c51ece8a-cab0-55bd-ac20-d786554d821c'
(
    hour DateTime,
    factor UInt8,
    rows_removed UInt64
)
ENGINE = SummingMergeTree
ORDER BY (hour, factor)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
