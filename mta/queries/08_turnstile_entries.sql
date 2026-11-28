-- Subway entries per month from 2010 to 2024, rebuilt from the turnstile registers. Each count is the rise of one turnstile's entry register between consecutive audits; resets and jumps over 5,000 in four hours are discarded.
SELECT
    toStartOfMonth(time) AS month,
    sum(delta) AS entries,
    bar(entries, 0, 200000000, 60) AS bar
FROM
(
    SELECT
        time,
        entries - lagInFrame(entries, 1, entries) OVER (PARTITION BY unit, control_area, scp ORDER BY time
                                                         ROWS BETWEEN 1 PRECEDING AND CURRENT ROW) AS delta
    FROM mta_subway_turnstiles
)
WHERE delta BETWEEN 0 AND 5000
GROUP BY month
ORDER BY month;
