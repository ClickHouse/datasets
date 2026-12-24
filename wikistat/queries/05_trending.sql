-- Pages whose views grew the most yesterday compared to the previous 7-day average.
-- The date is in a subquery so that the by_day projection is used: a bare yesterday() in the condition prevents it.
SELECT path, sumIf(views, day = yesterday()) AS yesterday_views, round(sumIf(views, day < yesterday()) / 7) AS avg_daily_before, round(yesterday_views / (sumIf(views, day < yesterday()) / 7 + 100), 1) AS growth
FROM (SELECT toDate(time) AS day, path, sum(hits) AS views FROM wikistat WHERE project = 'en' AND subproject = '' AND toDate(time) >= (SELECT yesterday() - 7) AND toDate(time) < (SELECT today()) GROUP BY day, path)
GROUP BY path HAVING yesterday_views > 10000
ORDER BY growth DESC LIMIT 1000;
