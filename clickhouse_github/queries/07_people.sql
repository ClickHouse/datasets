-- The most active participants in the organization's repositories, with their public profiles:
-- what they did, and where they say they are and work.
SELECT
    e.actor AS login,
    any(u.name) AS name,
    any(u.company) AS company,
    any(u.location) AS location,
    countIf(e.type = 'opened') AS opened,
    countIf(e.type IN ('commented', 'review_commented')) AS comments,
    countIf(e.type = 'reviewed') AS reviews,
    min(e.time) AS first_seen
FROM clickhouse_github_events AS e FINAL
LEFT JOIN
(
    SELECT id, argMax(name, updated_at) AS name, argMax(company, updated_at) AS company,
           argMax(location, updated_at) AS location
    FROM clickhouse_github_users GROUP BY id
) AS u ON e.actor_id = u.id
WHERE e.source = 'api' AND e.type IN ('opened', 'commented', 'review_commented', 'reviewed')
GROUP BY login
ORDER BY opened + comments + reviews DESC
LIMIT 1000;
