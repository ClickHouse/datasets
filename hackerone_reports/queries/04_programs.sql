-- Programs by the number of reports they disclosed, with the weakness each one sees most.
SELECT
    program,
    count() AS reports,
    countIf(bounty > 0) AS paid,
    sum(bounty) AS total_bounty,
    max(bounty) AS max_bounty,
    round(avg(upvotes), 1) AS avg_upvotes,
    topKIf(1)(weakness, weakness != '')[1] AS most_common_weakness
FROM hackerone_reports
GROUP BY program
ORDER BY reports DESC, program
LIMIT 1000;
