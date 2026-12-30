-- Monthly views of the five largest Wikipedias, desktop and mobile together.
SELECT toStartOfMonth(time) AS month, project, sum(hits) AS views FROM wikistat WHERE project IN ('en', 'ja', 'de', 'es', 'ru') AND subproject IN ('', 'm') GROUP BY month, project ORDER BY month, project
FORMAT Chart;
