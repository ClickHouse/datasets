-- Pages whose views grew the most yesterday compared to the previous 7-day average.
SELECT path, y AS yesterday_views, round(w / 7) AS avg_daily_before, round(y / (w / 7 + 100), 1) AS growth
FROM (SELECT path, sumIf(hits, time >= yesterday()) AS y, sumIf(hits, time < yesterday()) AS w FROM wikistat WHERE project = 'en' AND subproject = '' AND time >= yesterday() - 7 AND time < today() GROUP BY path HAVING y > 10000)
ORDER BY growth DESC LIMIT 1000;
