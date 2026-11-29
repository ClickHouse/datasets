-- How old is the ground? Mapped area by geologic era, from the small-scale maps that cover the
-- continents once.
-- Areas are spherical, in million km2, of the polygons as served. Precambrian shields and the
-- Cenozoic cover of basins and coastal plains take most of it.
SELECT
    multiIf(b_age > 2500, 'Archean', b_age > 541, 'Proterozoic', b_age > 252, 'Paleozoic',
            b_age > 66, 'Mesozoic', b_age IS NOT NULL, 'Cenozoic', 'unknown') AS era_of_oldest_rock,
    round(sum(areaSpherical(geom)) * 6371.0088 * 6371.0088 / 1e6, 2) AS million_km2,
    count() AS polygons
FROM datasets.macrostrat_map_polygons
WHERE scale = 'small'
GROUP BY era_of_oldest_rock
ORDER BY million_km2 DESC
