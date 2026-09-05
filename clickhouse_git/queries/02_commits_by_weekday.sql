-- What day of the week do commits usually occur?
SELECT dayOfWeek(time) AS day_of_week, count() AS c FROM clickhouse_commits GROUP BY day_of_week ORDER BY day_of_week;
