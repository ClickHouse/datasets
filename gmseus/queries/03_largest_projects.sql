-- The largest solar projects in the United States, by reported capacity.
-- Projects whose capacity equals the estimate are left out: no source reported it, so it was worked
-- out from the area of the outline, and the biggest of those are not believable. Ordered without this
-- filter, the list is led by unnamed outlines of over a gigawatt with no panel rows detected in them.
SELECT if(name = '', concat('unnamed (', source, ' ', native_id, ')'), name) AS project,
       state,
       install_year,
       capacity_mw_dc,
       capacity_mw_ac,
       round(project_area_m2 / 1e6, 1) AS land_km2,
       panel_rows,
       module_type,
       mount,
       storage_mw
FROM gmseus_projects
WHERE capacity_mw_dc != capacity_mw_dc_estimated
ORDER BY capacity_mw_dc DESC
LIMIT 1000;
