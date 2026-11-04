-- The languages spoken at home in American households, beyond the obvious two.
SELECT l.label AS language,
       formatReadableQuantity(sum(p.PWGTP)) AS speakers,
       round(avgWeighted(p.AGEP, p.PWGTP)) AS mean_age,
       round(100 * sumIf(p.PWGTP, p.ENG IN ('1', '2')) / sum(p.PWGTP), 1) AS pct_speaking_english_well
FROM acs_pums_person p
INNER JOIN acs_pums_labels l
    ON l.vintage = p.vintage AND l.period = p.period AND l.record_type = 'person'
   AND l.name = 'LANP' AND l.is_range = 0 AND l.lo = p.LANP
WHERE p.vintage = 2024 AND p.period = '1-Year'
GROUP BY language
HAVING sum(p.PWGTP) > 50000
ORDER BY sum(p.PWGTP) DESC
LIMIT 1000;
