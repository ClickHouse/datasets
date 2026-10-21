-- Where EuroSAT sampled from, by UTM zone.
--
-- The projection each patch is stored in is the zone its Sentinel-2 tile belongs to, so this
-- doubles as a map of the sampling. EPSG:32628 is the Canary Islands - Spain, and the EU, but
-- a thousand kilometres off Morocco and far south of everything else here.
SELECT crs,
       count() AS patches,
       round(min(lat), 2) AS min_lat,
       round(max(lat), 2) AS max_lat,
       round(min(lon), 2) AS min_lon,
       round(max(lon), 2) AS max_lon,
       topK(3)(label) AS commonest_labels
FROM eurosat
GROUP BY crs
ORDER BY patches DESC;
