-- AS0 ROAs: the signed statement that a prefix must not be originated by anyone. Which anchors
-- use the mechanism, and how that changed over time.
SELECT toStartOfYear(snapshot_date) AS year, tal, max(n) AS as0_roas
FROM (SELECT snapshot_date, tal, countIf(asn = 0) AS n FROM rpki_roas GROUP BY snapshot_date, tal)
GROUP BY year, tal HAVING as0_roas > 0 ORDER BY year, tal
FORMAT Chart
SETTINGS chart_series = 'tal';
