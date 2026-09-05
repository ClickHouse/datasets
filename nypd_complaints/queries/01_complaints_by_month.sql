-- Complaints by month of the report date, for the last full year.
SELECT dateName('month', date_reported) AS month, count() AS complaints, bar(complaints, 0, 50000, 80)
FROM nypd_complaints WHERE toYear(date_reported) = toYear(today()) - 1
GROUP BY month, toMonth(date_reported) AS m ORDER BY m;
