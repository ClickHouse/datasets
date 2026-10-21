-- Where the assessors see the most headroom: properties they graded F or G that they think
-- could reach C or better.
--
-- This is the retrofit queue as the EPC model sees it. It is a model - it assumes the
-- recommended work is done properly and the building behaves as the standard assessment
-- procedure says it will - but it is the only national-scale estimate there is.
SELECT local_authority_name AS authority,
       countIf(current_rating IN ('F','G')) AS currently_f_or_g,
       countIf(current_rating IN ('F','G') AND potential_rating IN ('A','B','C')) AS could_reach_c,
       round(100.0 * countIf(current_rating IN ('F','G') AND potential_rating IN ('A','B','C'))
             / nullIf(countIf(current_rating IN ('F','G')), 0), 1) AS pct_of_worst_fixable
FROM epc
WHERE current_rating IN ('A','B','C','D','E','F','G')
  AND potential_rating IN ('A','B','C','D','E','F','G')
GROUP BY authority
HAVING currently_f_or_g > 500
ORDER BY could_reach_c DESC
LIMIT 25;
