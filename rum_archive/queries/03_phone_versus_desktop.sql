-- The device gap, which is the single largest effect in real-user performance data.
SELECT devicetype,
       formatReadableQuantity(sum(beacons)) AS page_loads,
       round(sum(lcpavg * lcpcount) / sum(lcpcount)) AS lcp_ms,
       round(sum(ttfbavg * ttfbcount) / sum(ttfbcount)) AS ttfb_ms,
       round(sum(pltavg * pltcount) / sum(pltcount)) AS page_load_ms
FROM rum_archive_page_loads
WHERE feed = 'akamai' AND devicetype != '' AND lcpcount > 0
GROUP BY devicetype ORDER BY sum(beacons) DESC;
