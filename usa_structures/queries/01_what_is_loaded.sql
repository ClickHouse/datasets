-- The country by occupancy class: how many buildings, and how much floor they cover.
--
-- "Unclassified" is not a small residue. ORNL assigns a class where a parcel database or the
-- imagery supports one and leaves it blank otherwise, so this column is as much a map of which
-- counties keep good records as of what the buildings are.
SELECT occupancy,
       count() AS buildings,
       round(100.0 * count() / (SELECT count() FROM usa_structures), 1) AS pct,
       round(sum(area_m2) / 1e6) AS total_km2,
       round(avg(area_m2)) AS mean_m2,
       round(avg(height), 1) AS mean_height_m
FROM usa_structures
GROUP BY occupancy
ORDER BY buildings DESC;
