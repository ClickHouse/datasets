-- The web getting faster (or not), weighted by actual page loads rather than by site. avg of an
-- avg would weight a bucket of three beacons the same as one of three million, so every mean
-- here is weighted by `beacons`.
SELECT toStartOfMonth(date) AS month,
       round(sum(lcpavg * lcpcount) / sum(lcpcount)) AS lcp_ms,
       round(sum(clsavg * clscount) / sum(clscount), 4) AS cls,
       round(sum(inpavg * inpcount) / sum(inpcount)) AS inp_ms,
       round(sum(ttfbavg * ttfbcount) / sum(ttfbcount)) AS ttfb_ms,
       sum(beacons) AS page_loads
FROM rum_archive_page_loads
WHERE feed = 'akamai' AND lcpcount > 0
GROUP BY month ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'lcp_ms, inp_ms, ttfb_ms';
