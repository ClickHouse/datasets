-- The most pulled repositories the backfill has read, with their latest exact pull count and how
-- much it grew between the first and the last read.
--
-- Docker Hub's search only shows a bucket ("1B+"); the namespace listing gives the exact lifetime
-- count. Each namespace is read about once a month, so the growth column fills in over time.
SELECT
    repo,
    argMax(pull_count, fetched_at) AS pulls,
    pulls - argMin(pull_count, fetched_at) AS growth,
    dateDiff('day', min(fetched_at), max(fetched_at)) AS over_days,
    argMax(star_count, fetched_at) AS stars,
    formatReadableSize(argMax(storage_size, fetched_at)) AS stored,
    toDate(argMax(date_registered, fetched_at)) AS registered
FROM docker_hub_repositories
GROUP BY repo
ORDER BY pulls DESC
LIMIT 1000;
