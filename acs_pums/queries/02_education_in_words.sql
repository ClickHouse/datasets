-- Educational attainment of working-age Americans, with the codes translated.
--
-- This is what acs_pums_labels is for: SCHL is a two-character code and nobody remembers that 21
-- is a bachelor's degree. The join is on (vintage, name, lo) and only for non-range labels.
SELECT l.label AS education,
       formatReadableQuantity(sum(p.PWGTP)) AS people,
       round(100 * sum(p.PWGTP) / sum(sum(p.PWGTP)) OVER (), 1) AS pct
FROM acs_pums_person p
INNER JOIN acs_pums_labels l
    ON l.vintage = p.vintage AND l.period = p.period AND l.record_type = 'person'
   AND l.name = 'SCHL' AND l.is_range = 0 AND l.lo = p.SCHL
WHERE p.vintage = 2024 AND p.period = '1-Year' AND p.AGEP BETWEEN 25 AND 64
GROUP BY education
ORDER BY sum(p.PWGTP) DESC;
