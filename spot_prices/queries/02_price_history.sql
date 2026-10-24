-- Daily average spot price of an instance type in one zone.
SELECT date, round(avg(price), 4) AS avg_price, min(price), max(price) FROM aws_spot_prices WHERE region = 'us-east-1' AND az = 'a' AND type = 'c7i.8xlarge' AND product = 'Linux/UNIX' GROUP BY date ORDER BY date;
