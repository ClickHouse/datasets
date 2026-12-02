-- How many stars each dataset has on the website: a daily snapshot, appended by
-- lib/record-stars.sh on the writer.
--
-- The stars themselves are collected on a ClickHouse Cloud service (LOGS_CH_* in config.env), in
-- default.stars - one uniqCombined state of the starrers per dataset. That service is private,
-- and the website must not depend on anything but the published bucket (the writer and the site
-- are to be separated), so the counts are copied here and published beside datasets.monitoring
-- and datasets.table_stats, for the same reason as those: anyone who attaches the collection can
-- read them, the site among them.
--
-- Only the counts are copied, never the aggregate states: a uniqCombined state is a set of
-- hashes of whatever identifies a starrer, which is not ours to publish. And only for names that
-- are datasets of the repository - the source accepts any name it is sent, and has rows for
-- `swagger-ui` and `api-docs` from scanners probing the site.
--
-- The latest snapshot, which is what the website shows:
--
--     SELECT dataset, stars FROM datasets.dataset_stars
--     WHERE time = (SELECT max(time) FROM datasets.dataset_stars) ORDER BY stars DESC
--
-- And how one dataset gathered its stars:
--
--     SELECT time, stars FROM datasets.dataset_stars WHERE dataset = 'arxiv' ORDER BY time
--
-- Ordered by time first, so the latest snapshot is the last granule and a page that shows it
-- reads next to nothing from the bucket, however long the history grows.
ATTACH TABLE datasets.dataset_stars UUID '6ac66ab4-0cfb-5aa5-8406-c3e8407b8bdd'
(
    time DateTime COMMENT 'When the snapshot was taken; one value for every row of a snapshot',
    dataset LowCardinality(String) COMMENT 'The directory in the repository; the name in /dataset/<name>',
    stars UInt64 COMMENT 'Distinct starrers by uniqCombinedMerge on the source; exact but for hash collisions at these sizes'
)
ENGINE = MergeTree
ORDER BY (time, dataset)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
