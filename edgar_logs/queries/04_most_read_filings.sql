-- The single most-read documents, and whether they were read once by many or many times by few.
--
-- `requests_per_client` is the whole point of the pair of columns. A document near 1.0 was
-- looked at once each by a lot of different people, which is what public interest looks
-- like; a document in the tens or hundreds was fetched over and over by a handful of
-- addresses, which is what an automated pipeline looks like.
--
-- The filer's name comes from `edgar_filers`; see query 1 for why it is an array.
SELECT a.accession AS accession,
       any(a.cik) AS cik,
       groupUniqArray(f.name) AS filed_as,
       any(a.requests) AS requests,
       any(a.clients) AS clients,
       any(a.requests_per_client) AS requests_per_client
FROM (
    SELECT accession,
           any(cik) AS cik,
           count() AS requests,
           uniq(ip) AS clients,
           round(count() / uniq(ip), 1) AS requests_per_client
    FROM edgar_logs
    WHERE NOT idx AND code = 200
    GROUP BY accession
    ORDER BY requests DESC
    LIMIT 1000
) AS a
LEFT JOIN edgar_filers AS f ON f.cik = a.cik
GROUP BY accession
ORDER BY requests DESC;
