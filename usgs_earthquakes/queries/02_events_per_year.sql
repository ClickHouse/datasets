-- How many events the catalog holds per year, and how that splits by magnitude. The rise before about
-- 1970 is instrumentation, not seismicity: small events simply were not detected or reported.
SELECT
    toYear(time) AS year,
    count() AS events,
    countIf(mag >= 5) AS m5_plus,
    countIf(mag >= 7) AS m7_plus,
    bar(count(), 0, max(count()) OVER (), 60) AS chart
FROM usgs_earthquakes
WHERE year BETWEEN 1900 AND toYear(now())
GROUP BY year
ORDER BY year;
