-- What the database is for: given the networks a device can hear, where is it? A real client sends a
-- handful of BSSIDs and takes the centroid, weighted by signal strength - this is that, unweighted.
--
-- The spread is reported alongside because a BSSID can carry rows from several sources, and while they
-- almost always agree to within metres, a few disagree by thousands of kilometres. A centroid over
-- those is meaningless, and the spread is what tells you so.
SELECT
    count() AS rows_matched,
    uniqExact(bssid) AS access_points,
    round(avg(lat), 6) AS lat,
    round(avg(lon), 6) AS lon,
    round(greatCircleDistance(min(lon), min(lat), max(lon), max(lat))) AS spread_m
FROM mylnikov_wifi
WHERE bssid IN ('0001E3C290F9', '000C421F65E9', '000C422377FC');
