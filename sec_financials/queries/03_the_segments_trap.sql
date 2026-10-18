-- Why `segments = ''` is not optional.
--
-- The same tag, company and period summed two ways. The naive total adds every geographic and
-- product breakdown to the consolidated figure it is a breakdown of.
--
-- Note `n.ddate = s.period` as well. A 10-K presents three years of income statement, all tagged
-- qtrs = 4 at three different period ends, so pinning the fiscal year is not enough - without
-- this the "consolidated" column is three years added together, which is its own version of the
-- same mistake.
SELECT s.name,
       round(sumIf(n.value, n.segments = '' AND n.coreg = '') / 1e9, 2) AS consolidated_bn,
       round(sum(n.value) / 1e9, 2) AS naive_sum_bn,
       round(naive_sum_bn / nullIf(consolidated_bn, 0), 1) AS overcount,
       countIf(n.segments != '') AS segmented_rows
FROM sec_financials AS n
INNER JOIN sec_financials_submissions AS s USING (adsh)
WHERE n.tag = 'RevenueFromContractWithCustomerExcludingAssessedTax'
  AND n.qtrs = 4 AND n.uom = 'USD' AND n.ddate = s.period
  AND s.form = '10-K' AND s.fy = 2023 AND s.fp = 'FY'
GROUP BY s.name
HAVING consolidated_bn > 50
ORDER BY consolidated_bn DESC
LIMIT 15;
