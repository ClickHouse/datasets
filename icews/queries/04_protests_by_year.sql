-- Protest events per year, worldwide and in the countries with the most, from ICEWS (CAMEO root
-- 14, "protest") and POLECAT (event type PROTEST) where they overlap.
--
-- The two coders are different systems reading different source sets, so their counts are not
-- comparable to each other - only each one's own trend is. The overlap years (2018-2023) show how
-- far apart two machine-coded records of the same world can be.
SELECT year, icews, polecat, top_icews_countries
FROM
(
    SELECT toYear(event_date) AS year, count() AS icews, topK(3)(country) AS top_icews_countries
    FROM icews_events
    WHERE startsWith(cameo_code, '14')
    GROUP BY year
) AS i
FULL JOIN
(
    SELECT toYear(event_date) AS year, count() AS polecat
    FROM polecat_events WHERE event_type = 'PROTEST'
    GROUP BY year
) AS p USING (year)
ORDER BY year;
