-- Global mean temperature per year over stations reporting in every decade since 1950.
WITH stable AS (SELECT station FROM isd WHERE timestamp >= '1950-01-01' AND temperature IS NOT NULL GROUP BY station HAVING uniqExact(intDiv(toYear(timestamp), 10)) = intDiv(toYear(today()), 10) - 194)
SELECT toYear(timestamp) AS year, round(avg(temperature), 2) AS mean_temp FROM isd WHERE station IN stable AND temperature IS NOT NULL AND timestamp >= '1950-01-01' GROUP BY year ORDER BY year
FORMAT Chart;
