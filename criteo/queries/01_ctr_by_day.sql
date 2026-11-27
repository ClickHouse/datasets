-- Click-through rate and volume per day.
SELECT date, count() AS impressions, sum(clicked) AS clicks, round(avg(clicked) * 100, 3) AS ctr_percent FROM criteo GROUP BY date ORDER BY date;
