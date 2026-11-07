-- The subjects Congress actually spends its bills on, and which of them pass.
--
-- `policy_area` is the single top-level label the Congressional Research Service assigns, so
-- this is the cleanest answer to "what is Congress working on". The enactment rate is the
-- interesting column: the areas with the most bills are rarely the ones with the most laws.
SELECT policy_area,
       count() AS bills,
       countIf(became_law) AS laws,
       round(100 * countIf(became_law) / count(), 2) AS pct_enacted
FROM govinfo_bills
WHERE policy_area != ''
GROUP BY policy_area
HAVING bills > 500
ORDER BY bills DESC
LIMIT 25;
