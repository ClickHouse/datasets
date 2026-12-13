-- The busiest groups, and how long each one ran.
--
-- `newsgroup` is the first group the author listed, so this attributes a crossposted article to
-- one place. For "everything that was ever posted to X" the filter is `has(newsgroups, 'X')`.
SELECT newsgroup,
       count() AS articles,
       uniqExact(`from`) AS posters,
       toYear(min(date)) AS from_year,
       toYear(max(date)) AS to_year,
       round(avg(length(body))) AS avg_body_bytes
FROM textusenet_articles
WHERE date > '1980-01-01' AND newsgroup != ''
GROUP BY newsgroup
ORDER BY articles DESC
LIMIT 1000;
