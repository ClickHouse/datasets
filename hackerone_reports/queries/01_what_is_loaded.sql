-- What is loaded, by the year a report first appeared in the source.
--
-- 2019 includes everything disclosed before the source began, on 2019-04-19.
SELECT
    toYear(first_seen) AS year,
    count() AS reports,
    uniqExact(program) AS programs,
    countIf(bounty > 0) AS with_bounty,
    sum(bounty) AS total_bounty,
    max(upvotes) AS most_upvotes
FROM hackerone_reports
GROUP BY year
ORDER BY year;
