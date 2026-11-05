-- Both archives end to end: 1982-1991 off Henry Spencer's tapes, 2003-2021 off a news
-- server's spool, and the eleven years in between that neither of them has.
SELECT toYear(date) AS year, 'tapes (UTZOO)' AS source, count() AS articles
FROM usenet_articles WHERE date > '1979-01-01'
GROUP BY year
UNION ALL
SELECT toYear(date) AS year, 'spool (text backup)' AS source, count() AS articles
FROM usenet_text_articles WHERE date > '1979-01-01'
GROUP BY year
ORDER BY year, source;
