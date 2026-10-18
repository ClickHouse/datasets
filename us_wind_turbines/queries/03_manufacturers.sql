-- Who built the US wind fleet, and when each manufacturer's machines went in.
SELECT manufacturer,
       count() AS turbines,
       round(sum(turbine_capacity_kw) / 1e6, 2) AS gw,
       round(median(turbine_capacity_kw)) AS median_kw,
       min(project_year) AS first_year,
       max(project_year) AS last_year,
       uniqExact(model) AS models
FROM us_wind_turbines
WHERE manufacturer != '' AND project_year > 0
GROUP BY manufacturer
ORDER BY gw DESC
LIMIT 20;
