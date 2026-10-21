-- The properties assessed more than once, and whether the grade moved.
--
-- A quarter of UPRNs here carry several certificates and there is NO DATE to order them by,
-- so this can say that a property was graded both E and C but not which came first. That is
-- the central limitation of this extract; see the README. What it can still show is how often
-- a reassessment disagrees with the one before - which is often.
SELECT n_certificates,
       count() AS properties,
       countIf(n_ratings > 1) AS with_differing_grades,
       round(100.0 * countIf(n_ratings > 1) / count(), 1) AS pct_disagreeing
FROM (
    SELECT uprn, count() AS n_certificates, uniqExact(current_rating) AS n_ratings
    FROM epc
    WHERE uprn != ''
    GROUP BY uprn
)
GROUP BY n_certificates
ORDER BY n_certificates
LIMIT 10;
