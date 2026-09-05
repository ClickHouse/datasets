-- The most volatile instance types over the last 30 days (ratio of max to min price).
SELECT type, region, az, round(max(price) / min(price), 2) AS volatility, count() AS changes FROM aws_spot_prices WHERE time >= now() - INTERVAL 30 DAY AND product = 'Linux/UNIX' GROUP BY type, region, az HAVING changes > 100 ORDER BY volatility DESC LIMIT 20;
