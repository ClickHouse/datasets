-- Total pageviews by language edition in the last 7 days.
SELECT project, sum(hits) AS views FROM wikistat WHERE time >= now() - INTERVAL 7 DAY AND subproject = '' GROUP BY project ORDER BY views DESC LIMIT 1000;
