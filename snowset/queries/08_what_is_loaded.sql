-- Row counts and coverage for both tables.
SELECT * FROM (
    SELECT 'snowset_queries' AS table, count() AS rows,
           toString(min(created_time)) AS first, toString(max(end_time)) AS last,
           max(retrieved_at) AS retrieved FROM snowset_queries
    UNION ALL
    SELECT 'snowset_query_seconds', count(), toString(min(sec)), toString(max(sec)), max(retrieved_at)
    FROM snowset_query_seconds
)
ORDER BY rows DESC;
