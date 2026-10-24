-- The instance types whose price moved the most, over the AWS snapshot window.
--
-- Snapshots rather than events, so "how often it was observed" is the same for every row and the
-- ratio compares like with like.
SELECT
    instance_type,
    region,
    zone,
    round(max(price) / min(price), 2) AS swing,
    round(min(price), 4) AS cheapest,
    round(max(price), 4) AS dearest
FROM datasets.spot_prices
WHERE cloud = 'aws' AND observation = 'snapshot' AND price > 0
GROUP BY instance_type, region, zone
HAVING count() > 4000
ORDER BY swing DESC
LIMIT 20;
