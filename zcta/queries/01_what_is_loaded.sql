-- Every vintage, and the seam in the middle of them.
--
-- About 33,000 areas in each. The count jumps between 2019 and 2020 because the ZCTAs were
-- redrawn for the 2020 census - 2012-2019 are the 2010 definition, 2020 onward the 2020 one -
-- so that step is a change of construction and not a change on the ground.
SELECT vintage,
       count() AS areas,
       round(sum(land_m2) / 1e6) AS land_km2,
       round(sum(water_m2) / 1e6) AS water_km2,
       round(avg(length(geom)), 2) AS mean_polygons_per_area
FROM zcta
GROUP BY vintage
ORDER BY vintage;
