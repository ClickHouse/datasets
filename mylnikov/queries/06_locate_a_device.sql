-- What the database is for: given the networks a device can hear, where is it? A real client sends a
-- handful of BSSIDs and takes the centroid, weighted by signal strength - this is that, unweighted.
--
-- The spread is the extent of every row that matched: how far apart the access points are, plus how
-- far the sources reporting each one disagree. A few hundred metres is a device standing among them;
-- thousands of kilometres means one BSSID is claimed by two places and the centroid is meaningless.
SELECT
    count() AS rows_matched,
    uniqExact(bssid) AS access_points,
    -- named _est, not lat/lon: an alias that shadows a column is resolved before the column is, so
    -- `AS lon` would turn the min(lon) below into min(avg(lon)).
    round(avg(lat), 6) AS lat_est,
    round(avg(lon), 6) AS lon_est,
    round(greatCircleDistance(min(lon), min(lat), max(lon), max(lat))) AS spread_m
FROM mylnikov_wifi
-- three access points a device might hear at once, a few hundred metres from the Eiffel Tower
WHERE bssid IN ('5C338E0598B5', '181E784481C2', 'E0107FA16808');
