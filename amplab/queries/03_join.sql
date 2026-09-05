-- Benchmark query 3: join of rankings and visits in a date range.
SELECT sourceIP, sum(adRevenue) AS totalRevenue, avg(pageRank) AS pageRank
FROM amplab_rankings_1node AS r
INNER JOIN
(
    SELECT sourceIP, destinationURL AS pageURL, adRevenue
    FROM amplab_uservisits_1node
    WHERE visitDate > '1980-01-01' AND visitDate < '1980-04-01'
) AS v USING pageURL
GROUP BY sourceIP
ORDER BY totalRevenue DESC
LIMIT 1;
