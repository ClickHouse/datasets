-- What the collector has gathered, day by day: pushes seen in the feed, tag rows (live and
-- backfill), image layer rows and repository snapshots.
--
-- The feed shows about 60 pushes a minute; a day well under 80,000 updates is a day the collector
-- was down or the feed outran it (see the gap column).
SELECT
    day,
    sumIf(n, t = 'updates') AS updates,
    sumIf(n, t = 'tags live') AS tags_live,
    sumIf(n, t = 'tags backfill') AS tags_backfill,
    sumIf(n, t = 'layers') AS images_with_layers,
    sumIf(n, t = 'repositories') AS repository_snapshots,
    round(sumIf(n, t = 'gap') / 60) AS feed_gap_minutes
FROM
(
    SELECT 'updates' AS t, toDate(observed_at) AS day, count() AS n FROM docker_hub_updates GROUP BY day
    UNION ALL SELECT concat('tags ', via), toDate(first_seen_at) AS day, count() FROM docker_hub_tags GROUP BY via, day
    UNION ALL SELECT 'layers', toDate(observed_at) AS day, count() FROM docker_hub_layers GROUP BY day
    UNION ALL SELECT 'repositories', toDate(fetched_at) AS day, count() FROM docker_hub_repositories GROUP BY day
    UNION ALL SELECT 'gap', toDate(period_end) AS day, toUInt64(sum(feed_gap_seconds)) FROM docker_hub_collector GROUP BY day
)
GROUP BY day
ORDER BY day;
