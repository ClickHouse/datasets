-- Solar capacity, land and battery storage by state.
SELECT state,
       count() AS projects,
       round(sum(capacity_mw_dc) / 1000, 2) AS gw_dc,
       round(sum(project_area_m2) / 1e6, 1) AS land_km2,
       round(sum(project_area_m2) / 4046.86 / sum(capacity_mw_dc), 1) AS acres_per_mw_dc,
       round(sum(storage_mw)) AS reported_storage_mw,
       max(install_year) AS newest
FROM gmseus_projects
GROUP BY state
ORDER BY gw_dc DESC;
