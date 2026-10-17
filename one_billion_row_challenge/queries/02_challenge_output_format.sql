-- The same answer in the exact string the challenge compares against:
-- {Abha=-31.1/18.0/66.5, Abidjan=-25.9/26.0/74.6, ...}
SELECT '{' || arrayStringConcat(
    groupArray(station || '=' || toString(min) || '/' || toString(mean) || '/' || toString(max)),
    ', ') || '}' AS result
FROM (
    SELECT station,
           min(temperature) AS min,
           round(avg(temperature), 1) AS mean,
           max(temperature) AS max
    FROM one_billion_row_challenge
    GROUP BY station
    ORDER BY station
);
