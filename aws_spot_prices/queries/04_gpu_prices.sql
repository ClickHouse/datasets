-- Latest prices of GPU instances across all regions.
SELECT type, min(current) AS cheapest, argMin(region, current) AS cheapest_region, max(current) AS most_expensive
FROM (SELECT type, region, az, argMax(price, time) AS current FROM aws_spot_prices WHERE time >= now() - INTERVAL 1 DAY AND product = 'Linux/UNIX' AND type LIKE 'p%' OR type LIKE 'g%' GROUP BY type, region, az)
GROUP BY type ORDER BY type;
