-- Hour-of-day pattern of views for German vs. Japanese Wikipedia (last 30 days), normalized to percent of each language's total.
SELECT hour, round(de / sum(de) OVER () * 100, 2) AS de_percent, round(ja / sum(ja) OVER () * 100, 2) AS ja_percent
FROM (SELECT toHour(time) AS hour, sumIf(hits, project = 'de') AS de, sumIf(hits, project = 'ja') AS ja FROM wikistat WHERE time >= now() - INTERVAL 30 DAY AND project IN ('de', 'ja') GROUP BY hour)
ORDER BY hour;
