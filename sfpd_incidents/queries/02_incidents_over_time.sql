-- Reports per month over the whole record, with the 2018 changeover between the two source datasets.
SELECT toStartOfMonth(time) AS month, era, count() AS incidents
FROM sfpd_incidents
GROUP BY month, era
ORDER BY month
FORMAT Chart
SETTINGS chart_series = 'era';
