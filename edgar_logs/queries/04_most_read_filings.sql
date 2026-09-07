-- The single most-read documents, and whether they were read once by many or many times by few.
SELECT
    accession,
    any(cik) AS cik,
    count() AS requests,
    uniqExact(ip) AS clients,
    round(count() / uniqExact(ip), 1) AS requests_per_client
FROM datasets.edgar_logs
WHERE NOT idx AND code = 200
GROUP BY accession
ORDER BY requests DESC
LIMIT 30;
