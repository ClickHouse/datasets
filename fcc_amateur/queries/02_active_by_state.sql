-- Where the active licences are. `state` and a three-digit ZIP are the only geography kept;
-- see the note at the top of fcc_amateur_licenses.sql for why.
SELECT state, count() AS active,
       countIf(operator_class = 'E') AS extra,
       round(countIf(operator_class = 'E') / count() * 100, 1) AS pct_extra
FROM fcc_amateur_licenses
WHERE status = 'A' AND state != ''
GROUP BY state
ORDER BY active DESC
LIMIT 25;
