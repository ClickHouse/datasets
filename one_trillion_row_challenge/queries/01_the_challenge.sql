-- The One Trillion Row Challenge: min, mean and max per station, sorted alphabetically. The same
-- query as the billion-row one, over a thousand times the data.
SELECT station,
       min(temperature) AS min,
       round(avg(temperature), 1) AS mean,
       max(temperature) AS max
FROM one_trillion_row_challenge
GROUP BY station
ORDER BY station;
