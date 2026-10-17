-- How Americans get to work, and how long it takes them. JWTRNS is the means of transport and
-- JWMNP the travel time in minutes.
--
-- Note the vintage filter. JWTRNS replaced JWTR in 2019 and the code list changed with it, so
-- this cannot be run across the boundary without deciding what to do about that - which is why
-- the two columns are both kept, unmerged.
SELECT l.label AS means_of_transport,
       formatReadableQuantity(sum(p.PWGTP)) AS commuters,
       round(100 * sum(p.PWGTP) / sum(sum(p.PWGTP)) OVER (), 1) AS pct,
       round(avgWeighted(p.JWMNP, p.PWGTP)) AS mean_minutes
FROM acs_pums_person p
INNER JOIN acs_pums_labels l
    ON l.vintage = p.vintage AND l.period = p.period AND l.record_type = 'person'
   AND l.name = 'JWTRNS' AND l.is_range = 0 AND l.lo = p.JWTRNS
WHERE p.vintage = 2024 AND p.period = '1-Year' AND p.JWMNP > 0
GROUP BY means_of_transport
ORDER BY sum(p.PWGTP) DESC;
