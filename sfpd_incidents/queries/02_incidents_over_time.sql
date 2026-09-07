-- Reports per month over the whole record, with the 2018 changeover between the two source datasets.
SELECT toStartOfMonth(time) AS month, era, count() AS incidents,
       bar(count(), 0, max(count()) OVER (), 50) AS chart
FROM sfpd_incidents
GROUP BY month, era
ORDER BY month;
