-- The words of the titles, and how the reports that use them are paid and upvoted.
SELECT
    arrayJoin(arrayDistinct(extractAll(lower(title), '[a-z][a-z0-9_-]{2,}'))) AS word,
    count() AS reports,
    round(countIf(bounty > 0) / reports, 3) AS paid_share,
    round(avg(bounty)) AS avg_bounty,
    round(avg(upvotes), 1) AS avg_upvotes
FROM hackerone_reports
GROUP BY word
HAVING reports >= 50
ORDER BY avg_upvotes DESC
LIMIT 1000;
