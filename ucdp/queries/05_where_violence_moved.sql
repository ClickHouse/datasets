-- Where organised violence happens, decade by decade: each country's share of the decade's deaths,
-- top five per decade.
--
-- A country's position moves with its wars - Rwanda and the former Yugoslavia in the 1990s, Iraq
-- and Afghanistan in the 2000s, Syria in the 2010s, and Ukraine and Ethiopia since 2020. GED
-- starts in 1989, so the 1980 row is that one year.
SELECT
    decade,
    groupArray(5)((country, deaths, round(deaths / total, 3))) AS top_countries
FROM
(
    SELECT
        intDiv(year, 10) * 10 AS decade,
        country,
        sum(best) AS deaths,
        sum(sum(best)) OVER (PARTITION BY decade) AS total
    FROM ucdp_ged
    GROUP BY decade, country
    ORDER BY decade, deaths DESC
)
GROUP BY decade
ORDER BY decade;
