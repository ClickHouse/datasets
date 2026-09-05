-- Monthly mean temperature and precipitation of one station (Amsterdam Schiphol) over all years.
SELECT toMonth(timestamp) AS month, round(avg(temperature), 1) AS mean_temp, round(sum(precipitation) / uniqExact(toYear(timestamp)), 1) AS mean_monthly_precip_mm
FROM ghcnh WHERE station = 'NLM00006240' GROUP BY month ORDER BY month;
