-- JSONBench Q2: top event types together with unique users per event type.
SELECT
    data.commit.collection AS event,
    count() AS count,
    uniqExact(data.did) AS users
FROM jsonbench
WHERE data.kind = 'commit'
  AND data.commit.operation = 'create'
GROUP BY event
ORDER BY count DESC;
