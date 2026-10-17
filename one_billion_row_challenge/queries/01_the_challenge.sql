-- The One Billion Row Challenge, as asked: min, mean and max per station, sorted alphabetically.
-- The reference implementations print this as `station=min/mean/max`, rounded to one decimal.
SELECT station,
       min(temperature) AS min,
       round(avg(temperature), 1) AS mean,
       max(temperature) AS max
FROM one_billion_row_challenge
GROUP BY station
ORDER BY station;
