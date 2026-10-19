-- Which groups were crossposted together: the pairs that shared the most traffic. A rough map
-- of which communities overlapped.
SELECT least(a, b) AS group_a,
       greatest(a, b) AS group_b,
       count() AS articles
FROM
(
    SELECT arrayJoin(newsgroups) AS a, arrayJoin(newsgroups) AS b
    FROM usenet_articles
    WHERE length(newsgroups) > 1 AND date > '1979-01-01'
)
WHERE a != b
GROUP BY group_a, group_b
ORDER BY articles DESC
LIMIT 20;
