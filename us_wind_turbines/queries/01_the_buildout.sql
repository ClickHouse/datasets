-- How US wind was built, and how the machines grew. Capacity in megawatts, from the per-turbine
-- kilowatt column rather than the per-project one - project_capacity_mw is repeated on every
-- turbine of a project and summing it over turbines counts each project once per turbine.
SELECT project_year,
       count() AS turbines,
       round(sum(turbine_capacity_kw) / 1000) AS mw_added,
       round(avg(turbine_capacity_kw)) AS avg_turbine_kw,
       round(avg(hub_height_m)) AS avg_hub_height_m,
       round(avg(rotor_diameter_m)) AS avg_rotor_m
FROM us_wind_turbines
WHERE project_year > 0
GROUP BY project_year
ORDER BY project_year;
