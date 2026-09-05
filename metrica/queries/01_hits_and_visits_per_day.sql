-- Hits and visits per day (the classic JOIN from the ClickHouse test suite).
SELECT EventDate, hits, visits
FROM
(
    SELECT EventDate, count() AS hits FROM metrica_hits GROUP BY EventDate
) AS h
ANY LEFT JOIN
(
    SELECT StartDate AS EventDate, sum(Sign) AS visits FROM metrica_visits GROUP BY EventDate
) AS v USING EventDate
ORDER BY hits DESC
LIMIT 10;
