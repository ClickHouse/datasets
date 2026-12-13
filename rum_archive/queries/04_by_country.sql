-- Where the slow web is. TTFB is mostly network and server distance; LCP adds the device.
SELECT country,
       formatReadableQuantity(sum(beacons)) AS page_loads,
       round(sum(ttfbavg * ttfbcount) / sum(ttfbcount)) AS ttfb_ms,
       round(sum(lcpavg * lcpcount) / sum(lcpcount)) AS lcp_ms
FROM rum_archive_page_loads
WHERE feed = 'akamai' AND ttfbcount > 0 AND country != ''
GROUP BY country HAVING sum(beacons) > 10000000
ORDER BY ttfb_ms DESC LIMIT 1000;
