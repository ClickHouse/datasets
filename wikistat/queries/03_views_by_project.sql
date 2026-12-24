-- Total pageviews by language edition in the last 7 full days.
-- The date is in a subquery so that the by_day projection is used: a bare today() in the condition prevents it.
SELECT project, sum(hits) AS views FROM wikistat WHERE toDate(time) >= (SELECT today() - 7) AND toDate(time) < (SELECT today()) AND subproject = '' GROUP BY project ORDER BY views DESC LIMIT 1000;
