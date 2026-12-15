-- Downloads per gem, over the whole history. Compare clickgems_gem_downloads, RubyGems.org's own
-- counter, which starts in 2009 and counts differently.
--
-- Rebuilt whole from clickgems_downloads_per_day* at the end of every load, because a total cannot
-- be split by unit. A SummingMergeTree: rows with the same key may not have been merged yet, so
-- read it with sum(count).
ATTACH TABLE datasets.clickgems_downloads_total UUID 'aae94b62-3a25-55ed-906d-beaf1e4eb4cb'
(
    gem String,
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (gem)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
