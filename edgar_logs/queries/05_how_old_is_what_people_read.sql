-- How far back people read. The middle group of an accession number is the year the filing was
-- accepted, so the age of a request is the gap between that and the day it was fetched.
WITH toUInt16(splitByChar('-', accession)[2]) AS yy,
     if(yy > 90, 1900 + yy, 2000 + yy) AS filed_year
SELECT
    toYear(time) - filed_year AS age_years,
    count() AS requests,
    bar(count(), 0, max(count()) OVER (), 60) AS chart
FROM datasets.edgar_logs
WHERE length(splitByChar('-', accession)) = 3 AND age_years BETWEEN 0 AND 30
GROUP BY age_years
ORDER BY age_years;
