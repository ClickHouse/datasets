-- The first three bytes of a BSSID are the manufacturer's OUI, so the prefix distribution is a census
-- of who makes the access points people actually have.
SELECT
    substring(bssid, 1, 6) AS oui,
    count() AS access_points,
    round(100 * count() / (SELECT count() FROM mylnikov_wifi), 3) AS pct
FROM mylnikov_wifi
GROUP BY oui
ORDER BY access_points DESC
LIMIT 1000;
