-- The largest balance sheets in the most recent complete fiscal year.
-- qtrs = 0 because Assets is a point-in-time measure, not a flow.
SELECT s.name, s.sic, round(max(n.value) / 1e9) AS assets_billion_usd
FROM sec_financials AS n
INNER JOIN sec_financials_submissions AS s USING (adsh)
WHERE n.tag = 'Assets' AND n.qtrs = 0 AND n.uom = 'USD'
  AND n.segments = '' AND n.coreg = ''
  AND s.form = '10-K' AND s.fy = 2023 AND s.fp = 'FY'
GROUP BY s.name, s.sic
ORDER BY assets_billion_usd DESC
LIMIT 25;
