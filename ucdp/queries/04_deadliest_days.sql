-- The deadliest single events UCDP has coded to a precise day since 1989.
--
-- date_prec = 1 keeps only events dated to the exact day; event_clarity = 1 drops the aggregates
-- UCDP uses when sources report a total over many incidents. What is left are individual massacres
-- and battles, with the source UCDP coded them from.
SELECT
    date_start AS day,
    country,
    multiIf(type_of_violence = 1, 'state-based', type_of_violence = 2, 'non-state', 'one-sided') AS type,
    dyad_name,
    where_coordinates AS place,
    best AS deaths,
    low,
    high,
    substring(source_headline, 1, 80) AS headline
FROM ucdp_ged
WHERE date_prec = 1 AND event_clarity = 1
ORDER BY best DESC
LIMIT 1000;
