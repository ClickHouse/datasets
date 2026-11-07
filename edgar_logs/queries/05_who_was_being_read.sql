-- The companies people actually looked up, by name.
--
-- The access log carries a Central Index Key and nothing else, so on its own it cannot tell
-- you who was being read. edgar_filers is the SEC's own CIK-to-name list and covers 87.0% of
-- the 701,256 CIKs in the log.
--
-- The join needs an aggregate. edgar_filers holds every name a CIK has ever filed under, with
-- no date and no flag for the current one, so 5.87% of CIKs match more than one row -
-- and the extra rows are often the point. CIK 19617 comes back as CHEMICAL BANKING CORP,
-- CHASE MANHATTAN CORP /DE/, J P MORGAN CHASE & CO and JPMORGAN CHASE & CO: four decades of
-- bank mergers in one cell. `groupUniqArray` keeps them rather than pretending there is one
-- answer; `any(name)` picks an arbitrary one, which for Apple is the 1990s one.
SELECT l.cik AS cik,
       groupUniqArray(f.name) AS filed_as,
       any(l.requests) AS requests,
       any(l.distinct_clients) AS distinct_clients
FROM (
    SELECT cik, count() AS requests, uniqExact(ip) AS distinct_clients
    FROM edgar_logs
    WHERE NOT crawler
    GROUP BY cik
    ORDER BY requests DESC
    LIMIT 25
) AS l
LEFT JOIN edgar_filers AS f ON f.cik = l.cik
GROUP BY cik
ORDER BY requests DESC;
