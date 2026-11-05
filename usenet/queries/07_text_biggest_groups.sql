-- The busiest groups of the 2000s. `spool_group` is the directory this server filed the
-- article under, which is the sort key and counts each article exactly once.
SELECT spool_group,
       count() AS articles,
       uniqExact(`from`) AS posters,
       min(date) AS first,
       max(date) AS last
FROM usenet_text_articles
WHERE date > '1990-01-01'
GROUP BY spool_group
ORDER BY articles DESC
LIMIT 25;
