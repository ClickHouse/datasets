-- Why `segments = ''` is not optional.
--
-- The same tag, the same company, the same period, summed two ways. The naive total adds every
-- geographic and product breakdown to the consolidated figure it is a breakdown of.
SELECT s.name,
       round(sumIf(n.value, n.segments = '' AND n.coreg = '') / 1e9, 2) AS consolidated_bn,
       round(sum(n.value) / 1e9, 2) AS naive_sum_bn,
       countIf(n.segments != '') AS segmented_rows
FROM sec_financials AS n
INNER JOIN sec_financials_submissions AS s USING (adsh)
WHERE n.tag = 'RevenueFromContractWithCustomerExcludingAssessedTax'
  AND n.qtrs = 4 AND n.uom = 'USD' AND s.form = '10-K' AND s.fy = 2023
GROUP BY s.name
HAVING consolidated_bn > 50
ORDER BY consolidated_bn DESC
LIMIT 15;
