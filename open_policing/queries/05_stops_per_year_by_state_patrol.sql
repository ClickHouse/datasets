-- Stops per year by each state patrol, as far as its records go. The years an agency covers
-- differ widely, and a sudden jump or fall is as often a change in what was recorded as in what
-- the patrol did, so the README entry for the location should be read before reading a trend.
SELECT
    state,
    groupArray((year, stops)) AS stops_per_year
FROM
(
    SELECT state, toYear(date) AS year, count() AS stops
    FROM open_policing_stops
    WHERE city = 'Statewide' AND date IS NOT NULL
    GROUP BY state, year
    ORDER BY state, year
)
GROUP BY state
ORDER BY state;
