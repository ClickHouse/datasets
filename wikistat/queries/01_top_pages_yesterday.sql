-- The most viewed English Wikipedia pages yesterday.
-- The date is in a subquery so that the by_day projection is used: a bare yesterday() in the condition prevents it.
SELECT path, sum(hits) AS views FROM wikistat WHERE project = 'en' AND subproject = '' AND toDate(time) = (SELECT yesterday()) GROUP BY path ORDER BY views DESC LIMIT 1000;
