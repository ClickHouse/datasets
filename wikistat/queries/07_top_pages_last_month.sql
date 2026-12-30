-- The most viewed English Wikipedia pages of the last full month.
-- The date is in a subquery so that the by_month projection is used: a bare today() in the condition prevents it.
SELECT path, sum(hits) AS views FROM wikistat WHERE project = 'en' AND subproject = '' AND toStartOfMonth(time) = (SELECT toStartOfMonth(today()) - INTERVAL 1 MONTH) GROUP BY path ORDER BY views DESC LIMIT 1000;
