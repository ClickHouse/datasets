-- The busiest newsgroups of the 1980s.
--
-- `has(newsgroups, ...)` rather than `newsgroup = ...` is the honest filter when you want a
-- specific group, because a fifth of articles are crossposted and `newsgroup` only records the
-- first one the author listed. Here we group by the primary, which is what "where it belongs"
-- usually means.
SELECT newsgroup,
       count() AS articles,
       uniqExact(`from`) AS posters,
       toYear(min(date)) AS from_year,
       toYear(max(date)) AS to_year
FROM usenet_articles
WHERE date > '1979-01-01' AND newsgroup != ''
GROUP BY newsgroup
ORDER BY articles DESC
LIMIT 25;
