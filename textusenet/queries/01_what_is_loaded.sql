-- What is actually here, by hierarchy.
--
-- Group by `hierarchy` rather than by the leading component of `newsgroup`: `hierarchy` is the
-- spool each article was loaded from, while `newsgroup` is what the poster typed, and the two
-- disagree on every crossposted article. See 04 for what that costs.
SELECT hierarchy,
       count() AS articles,
       uniqExact(newsgroup) AS groups,
       uniqExact(`from`) AS posters,
       toYear(min(date)) AS from_year,
       toYear(max(date)) AS to_year
FROM textusenet_articles
WHERE date > '1980-01-01'
GROUP BY hierarchy
ORDER BY articles DESC
LIMIT 1000;
