-- What rock is under Madison, Wisconsin? Every geologic map polygon that covers the point, at each
-- map scale, with its age and description.
-- The large-scale map says sandstone of the Cambrian; the small-scale world maps say Paleozoic
-- sedimentary rock - the same ground at four levels of generalisation, which is why a map query
-- has to choose a scale.
WITH (-89.4012, 43.0731) AS p
SELECT
    scale,
    name,
    best_int_name AS age,
    b_age AS bottom_ma,
    t_age AS top_ma,
    substring(descrip, 1, 120) AS description,
    s.name AS source_map
FROM datasets.macrostrat_map_polygons AS m
LEFT JOIN datasets.macrostrat_map_sources AS s ON s.source_id = m.source_id
WHERE arrayExists(poly -> pointInPolygon(p, poly), geom)
ORDER BY indexOf(['large', 'medium', 'small', 'tiny'], scale)
