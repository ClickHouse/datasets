-- Where the samples come from: analyses per 10-degree cell
-- The ocean ridges and the drilling sites are the busiest cells; on land, the rifts, arcs and
-- kimberlite fields.
SELECT floor(latitude / 10) * 10 AS lat,
       floor(longitude / 10) * 10 AS lon,
       count() AS analyses,
       uniqExact(sample_id) AS samples,
       topK(3)(rock_class) AS rocks
FROM earthchem_analyses
WHERE latitude IS NOT NULL
GROUP BY lat, lon
ORDER BY analyses DESC
LIMIT 1000;
