-- The repositories pushed most often in the last day, as the live feed saw them.
--
-- A push is one update in the feed; a CI pipeline that pushes ten tags in a minute may show as one.
-- tags_moved counts the distinct tags that moved, from the live tag reads.
SELECT
    u.repo,
    u.pushes,
    t.tags_moved,
    u.pull_count_bucket,
    u.architectures
FROM
(
    SELECT repo, count() AS pushes, any(pull_count_bucket) AS pull_count_bucket,
           arrayDistinct(arrayFlatten(groupArray(architectures))) AS architectures
    FROM docker_hub_updates
    WHERE updated_at >= now() - INTERVAL 1 DAY
    GROUP BY repo
) AS u
LEFT JOIN
(
    SELECT repo, uniqExact(tag) AS tags_moved
    FROM docker_hub_tags
    WHERE tag_last_pushed >= now() - INTERVAL 1 DAY
    GROUP BY repo
) AS t USING (repo)
ORDER BY u.pushes DESC
LIMIT 1000;
