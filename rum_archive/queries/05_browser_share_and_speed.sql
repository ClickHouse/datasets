-- Browser share by real page loads, and whether the big ones differ once you hold the metric
-- fixed. This is the kind of question CrUX cannot answer at all, being Chrome only.
SELECT useragentfamily,
       formatReadableQuantity(sum(beacons)) AS page_loads,
       round(100 * sum(beacons) / sum(sum(beacons)) OVER (), 2) AS pct,
       round(sum(lcpavg * lcpcount) / sum(lcpcount)) AS lcp_ms
FROM rum_archive_page_loads
WHERE feed = 'akamai' AND useragentfamily != '' AND lcpcount > 0
GROUP BY useragentfamily ORDER BY sum(beacons) DESC LIMIT 1000;
