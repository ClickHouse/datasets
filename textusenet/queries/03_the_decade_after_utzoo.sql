-- Usenet's second decade, which is the decade the UTZOO tapes do not cover.
--
-- [usenet](../usenet/) ends in June 1991 with a few hundred thousand articles a year. Run this
-- next to the same query there to see the scale change - and the fall after 2005, when the
-- groups emptied into web forums.
SELECT toYear(date) AS year,
       count() AS articles,
       uniqExact(newsgroup) AS groups,
       uniqExact(`from`) AS posters,
       round(avg(length(body))) AS avg_body_bytes
FROM textusenet_articles
WHERE date > '1980-01-01' AND date < '2025-01-01'
GROUP BY year
ORDER BY year;
