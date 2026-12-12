-- The spring that would not come: March 2013 was the coldest in the UK for fifty years, and the
-- last week of it was colder than any week of that winter. Half a million heating decisions, in
-- aggregate, by day.
SELECT toDate(time) AS day,
       round(avg(kwh) * 48, 2) AS mean_household_kwh_per_day,
       round(quantile(0.9)(kwh) * 48, 2) AS p90_household_kwh_per_day,
       uniqExact(household) AS households
FROM london_smart_meters
WHERE kwh IS NOT NULL AND time >= '2013-03-01' AND time < '2013-05-01'
GROUP BY day
ORDER BY day
FORMAT Chart
SETTINGS chart_y = 'mean_household_kwh_per_day, p90_household_kwh_per_day';
