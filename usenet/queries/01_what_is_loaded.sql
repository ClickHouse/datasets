-- The archive by year and hierarchy: how Usenet grew over its first decade.
SELECT toYear(date) AS year,
       count() AS articles,
       uniqExact(newsgroup) AS groups,
       uniqExact(`from`) AS posters,
       round(100.0 * countIf(startsWith(newsgroup, 'comp.')) / count(), 1) AS pct_comp
FROM usenet_articles
WHERE date > '1979-01-01' AND date < '1995-01-01'
GROUP BY year
ORDER BY year;
