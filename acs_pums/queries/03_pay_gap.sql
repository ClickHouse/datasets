-- The gender pay gap among full-time year-round workers, by occupation.
--
-- Weighted, because an unweighted average over PUMS is an average over the Census Bureau's
-- sampling design rather than over America. WKHP is usual hours per week and WKWN weeks worked.
SELECT l.label AS occupation,
       round(avgWeightedIf(p.WAGP, p.PWGTP, p.SEX = '1')) AS men_usd,
       round(avgWeightedIf(p.WAGP, p.PWGTP, p.SEX = '2')) AS women_usd,
       round(100 * avgWeightedIf(p.WAGP, p.PWGTP, p.SEX = '2')
                 / avgWeightedIf(p.WAGP, p.PWGTP, p.SEX = '1'), 1) AS women_pct_of_men,
       formatReadableQuantity(sum(p.PWGTP)) AS workers
FROM acs_pums_person p
INNER JOIN acs_pums_labels l
    ON l.vintage = p.vintage AND l.period = p.period AND l.record_type = 'person'
   AND l.name = 'SOCP' AND l.is_range = 0 AND l.lo = p.SOCP
WHERE p.vintage = 2024 AND p.period = '1-Year'
  AND p.WKHP >= 35 AND p.WKWN >= 50 AND p.WAGP > 0
GROUP BY occupation
HAVING count() > 400
ORDER BY women_pct_of_men
LIMIT 25;
