-- The two small categories that behave differently: offshore turbines, and sites rebuilt with
-- new machines on existing foundations.
SELECT multiIf(is_offshore, 'offshore', is_retrofit, 'retrofit on an existing site', 'onshore, new') AS kind,
       count() AS turbines,
       round(sum(turbine_capacity_kw) / 1000) AS mw,
       round(avg(turbine_capacity_kw)) AS avg_kw,
       round(avg(hub_height_m)) AS avg_hub_m,
       min(project_year) AS first_year,
       max(project_year) AS last_year
FROM us_wind_turbines
GROUP BY kind
ORDER BY turbines DESC;
