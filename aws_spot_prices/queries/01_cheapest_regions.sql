-- Cheapest regions for a given instance type right now (latest price per zone).
SELECT region, az, argMax(price, time) AS current_price FROM aws_spot_prices WHERE type = 'm7i.4xlarge' AND product = 'Linux/UNIX' AND time >= now() - INTERVAL 1 DAY GROUP BY region, az ORDER BY current_price LIMIT 20;
