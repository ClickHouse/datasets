-- What pages pull in from elsewhere, and how slow it is. The resources table is the only public
-- dataset that measures third parties from inside the browser rather than from a synthetic test.
SELECT initiatortype,
       formatReadableQuantity(sum(beacons)) AS fetches,
       round(sum(durationavg * durationcount) / sum(durationcount)) AS duration_ms
FROM rum_archive_resources
WHERE durationcount > 0 AND initiatortype != ''
GROUP BY initiatortype ORDER BY sum(beacons) DESC LIMIT 20;
