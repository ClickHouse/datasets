-- People and robots read different things.
--
-- Split each filer's traffic by the client's declared crawler flag and the two populations
-- barely overlap. The names that dominate human reading are the ones in the news; the names
-- that dominate crawler reading are whatever the indexers walk in order, which is closer to
-- a list of everyone who has ever filed.
--
-- `human_share` is the column to sort on. Near 1.0 is a filer people went looking for; near
-- 0.0 is one nobody asked about and the bots found anyway. The flag is self-declared and
-- most crawlers do not set it — see query 6 — so this understates the robot side rather
-- than overstating it.
--
-- The name join is the one described in query 1, and this is where its awkwardness pays:
-- a CIK that has changed hands shows every name it has filed under, so a company people are
-- reading under its new name is still findable under the old one.
SELECT l.cik AS cik,
       groupUniqArray(f.name) AS filed_as,
       any(l.human) AS human_requests,
       any(l.robot) AS robot_requests,
       round(any(l.human) / (any(l.human) + any(l.robot)), 3) AS human_share
FROM (
    SELECT cik,
           countIf(NOT crawler) AS human,
           countIf(crawler) AS robot
    FROM edgar_logs
    GROUP BY cik
    ORDER BY human DESC
    LIMIT 1000
) AS l
LEFT JOIN edgar_filers AS f ON f.cik = l.cik
GROUP BY cik
ORDER BY human_requests DESC;
