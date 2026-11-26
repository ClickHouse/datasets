-- How often the MBTA published a new schedule, per year: a handful a year until 2016, every few days since 2019.
SELECT toYear(gtfs_active_date) AS year, count() AS versions, countIf(gtfs_end_date < gtfs_active_date) AS superseded_the_same_day
FROM mbta_gtfs_feed_info
GROUP BY year ORDER BY year;
