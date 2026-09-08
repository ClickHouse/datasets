-- JSONBench Q1: top event types.
SELECT
    data.commit.collection AS event,
    count() AS count
FROM jsonbench
GROUP BY event
ORDER BY count DESC;
