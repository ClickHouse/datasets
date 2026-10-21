-- Which local authorities have the most efficient stock, and which the least.
--
-- A and B are overwhelmingly new build, so the top of this list tracks where building has
-- happened this century rather than where anyone retrofitted. The bottom is rural Wales and
-- the Pennines: solid stone walls, off the gas grid, nothing cheap to do about either.
SELECT local_authority_name AS authority,
       count() AS certificates,
       round(100.0 * countIf(current_rating IN ('A','B')) / count(), 1) AS pct_a_or_b,
       round(100.0 * countIf(current_rating IN ('F','G')) / count(), 1) AS pct_f_or_g,
       round(avg(position('ABCDEFG', current_rating)), 2) AS mean_grade_1a_7g
FROM epc
WHERE current_rating IN ('A','B','C','D','E','F','G')
GROUP BY authority
HAVING certificates > 10000
ORDER BY pct_f_or_g DESC
LIMIT 25;
