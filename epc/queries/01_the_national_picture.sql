-- How England and Wales are graded, and how much better the assessors think they could be.
--
-- Remember these are certificates, not buildings: a property reassessed three times is three
-- rows. The shape of the distribution is still the right shape - D and C are where the
-- housing stock sits - but a count here is a count of assessments.
SELECT current_rating,
       count() AS certificates,
       round(100.0 * count() / (SELECT count() FROM epc), 1) AS pct,
       round(100.0 * countIf(potential_rating < current_rating) / count(), 1) AS pct_could_improve
FROM epc
WHERE current_rating IN ('A','B','C','D','E','F','G')
GROUP BY current_rating
ORDER BY current_rating;
