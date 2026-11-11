-- Where the holes are, and they are not where you would guess.
--
-- `value` is NULL when the source writes '-', which means the figure was suppressed to protect a
-- respondent, not collected, or not applicable to the cell. In the household and price surveys
-- that is a rounding error; in the injury and wage surveys, where a cell can be a single employer
-- in a single state, it is a large and non-random fraction of the table - and a loader that read
-- '-' as 0.0 would put a zero injury count on exactly the cells BLS declined to describe.
--
-- The share is the point. A survey that is 40% suppressed is not a survey you can aggregate
-- without saying what you did about the gaps.
SELECT
    o.survey,
    any(s.title) AS survey_name,
    formatReadableQuantity(count()) AS rows,
    round(countIf(o.value IS NULL) * 100.0 / count(), 1) AS missing_pct
FROM bls_observations AS o
INNER JOIN bls_surveys AS s ON s.survey = o.survey
GROUP BY o.survey
HAVING count() > 100000
ORDER BY missing_pct DESC
LIMIT 20;
