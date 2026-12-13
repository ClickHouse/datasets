-- The values of feature icat1 with the highest click-through rate (min 1 M impressions).
SELECT icat1, count() AS impressions, round(avg(clicked) * 100, 2) AS ctr_percent FROM criteo WHERE icat1 IS NOT NULL GROUP BY icat1 HAVING impressions > 1000000 ORDER BY ctr_percent DESC LIMIT 1000;
