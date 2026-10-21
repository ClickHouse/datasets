-- Buildings standing on low ground, by state.
--
-- `elev_low` is the adjacent ground at the building's lowest corner, which is the number a
-- flood model wants - not the roof, and not an average over the parcel. Below two metres is
-- the band that storm surge reaches on the Gulf and Atlantic coasts.
SELECT state,
       countIf(elev_low < 2) AS below_2m,
       count() AS buildings,
       round(100.0 * countIf(elev_low < 2) / count(), 2) AS pct_below_2m,
       round(sum(if(elev_low < 2, area_m2, 0)) / 1e6, 1) AS built_km2_below_2m
FROM usa_structures
WHERE elev_low IS NOT NULL AND state != ''
GROUP BY state
HAVING buildings > 100000
ORDER BY pct_below_2m DESC
LIMIT 25;
