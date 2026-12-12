-- A decade of one instance type in one region, from the AWS price-change feed.
--
-- These are events, so each row is a change rather than a tick of a clock: avg() here is the
-- average of the prices AWS announced, not the average price over time. Good enough to see the
-- shape of a decade; use the snapshots if you need a time-weighted number.
SELECT
    toStartOfMonth(date) AS month,
    round(avg(price), 4) AS avg_price,
    round(min(price), 4) AS min_price,
    round(max(price), 4) AS max_price,
    count() AS changes
FROM spot_prices
WHERE cloud = 'aws' AND region = 'us-east-1' AND instance_type = 'c3.2xlarge'
  AND product = 'Linux/UNIX' AND observation = 'event'
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'avg_price, min_price';
