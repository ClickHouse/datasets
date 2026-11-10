-- The largest ZCTAs are in Alaska and the smallest are single city blocks.
--
-- 99557 is Aniak, Alaska: 35,431 km2 of land, which is larger than Belgium and is served by
-- one post office reachable by air and river. At the other end are Manhattan and downtown
-- Chicago ZCTAs of a few hundredths of a square kilometre - a single building's worth.
--
-- This is the shape of the whole dataset: a ZIP Code is a delivery arrangement, so its area
-- says how far apart the addresses are, not how much space anybody administers.
SELECT 'largest' AS end, zcta, round(land_m2 / 1e6, 2) AS land_km2, lat, lon
FROM zcta WHERE vintage = (SELECT max(vintage) FROM zcta)
ORDER BY land_m2 DESC LIMIT 10
UNION ALL
SELECT 'smallest', zcta, round(land_m2 / 1e6, 4), lat, lon
FROM zcta WHERE vintage = (SELECT max(vintage) FROM zcta) AND land_m2 > 0
ORDER BY land_m2 ASC LIMIT 10;
