-- Highest dew point temperature per station in 2023.
SELECT StationId, max(Td) AS max_td
FROM tw_weather WHERE toYear(MeasuredDate) = 2023 AND Td IS NOT NULL
GROUP BY StationId ORDER BY max_td DESC LIMIT 1000;
