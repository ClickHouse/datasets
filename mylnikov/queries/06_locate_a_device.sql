-- What the database is for: given the networks a device can hear, where is it? A real client sends a
-- handful of BSSIDs and takes the centroid, weighted by signal strength - this is that, unweighted.
SELECT
    count() AS matched,
    round(avg(lat), 6) AS lat,
    round(avg(lon), 6) AS lon
FROM mylnikov_wifi
WHERE bssid IN ('0001E3C290F9', '000C421F65E9', '000C422377FC');
