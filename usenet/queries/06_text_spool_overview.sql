-- The second archive, by year: the spool that picks up twelve years after the tapes stop.
-- `usenet_articles` ends in 1991 and `usenet_text_articles` starts in 2003, so this is the
-- same network two decades on, carried by a news server rather than by UUCP.
SELECT toYear(date) AS year,
       count() AS articles,
       uniqExact(spool_group) AS groups,
       uniqExact(`from`) AS posters,
       formatReadableSize(sum(length(body))) AS text
FROM usenet_text_articles
WHERE date > '1990-01-01'
GROUP BY year
ORDER BY year;
