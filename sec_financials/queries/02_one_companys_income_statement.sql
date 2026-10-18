-- Apple's annual income statement as filed, in the order it was presented.
--
-- Note every part of the WHERE: qtrs = 4 for the annual figure rather than a quarter,
-- segments = '' and coreg = '' for the consolidated number rather than a breakdown. Drop any of
-- them and the statement gains rows that are components of other rows.
SELECT p.line, p.plabel, round(n.value / 1e9, 2) AS billion_usd
FROM sec_financials_submissions AS s
INNER JOIN sec_financials_presentation AS p USING (adsh)
INNER JOIN sec_financials AS n ON n.adsh = p.adsh AND n.tag = p.tag AND n.version = p.version
WHERE s.cik = 320193 AND s.form = '10-K' AND s.fy = 2023 AND s.fp = 'FY'
  AND p.stmt = 'IS' AND n.qtrs = 4 AND n.segments = '' AND n.coreg = ''
  AND n.ddate = s.period AND n.uom = 'USD'
ORDER BY p.report, p.line;
