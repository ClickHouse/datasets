-- When companies say they were founded. Round decades are visibly over-reported, and the drop after
-- 2023 is the snapshot's own edge rather than a recession.
SELECT
    founded AS year,
    count() AS companies,
    bar(count(), 0, max(count()) OVER (), 60) AS chart
FROM datasets.companies
WHERE founded BETWEEN 1900 AND 2023
GROUP BY year
ORDER BY year DESC
LIMIT 60;
