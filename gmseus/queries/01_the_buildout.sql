-- US solar farms by the year they were installed.
-- Years come from the source where it reports one and from Landsat images otherwise. 2026 is left
-- out: version 3.0 has only a handful of projects from it.
SELECT makeDate(install_year, 1, 1) AS year,
       sum(capacity_mw_dc) / 1000 AS gw_dc
FROM gmseus_projects
WHERE install_year BETWEEN 2006 AND 2025
GROUP BY year
ORDER BY year
FORMAT Chart;
