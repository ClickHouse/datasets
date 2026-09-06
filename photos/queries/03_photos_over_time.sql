-- When the photos were taken, and how much attention they got.
SELECT
    toYear(datetaken) AS year,
    count() AS photos,
    round(avg(count_views)) AS avg_views,
    round(avg(count_faves), 2) AS avg_faves,
    bar(count(), 0, max(count()) OVER (), 60) AS chart
FROM photos
WHERE datetaken >= '2000-01-01' AND datetaken < now()
GROUP BY year
ORDER BY year;
