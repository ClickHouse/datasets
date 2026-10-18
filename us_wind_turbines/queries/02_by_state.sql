-- Installed capacity by state, counting each project once.
SELECT state,
       count() AS turbines,
       uniqExact(project_name) AS projects,
       round(sum(turbine_capacity_kw) / 1e6, 2) AS gw_installed,
       round(avg(turbine_capacity_kw)) AS avg_turbine_kw,
       max(project_year) AS newest_project
FROM us_wind_turbines
GROUP BY state
ORDER BY gw_installed DESC;
