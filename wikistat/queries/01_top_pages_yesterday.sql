-- The most viewed English Wikipedia pages yesterday.
SELECT path, sum(hits) AS views FROM wikistat WHERE project = 'en' AND subproject = '' AND time >= yesterday() AND time < today() GROUP BY path ORDER BY views DESC LIMIT 1000;
