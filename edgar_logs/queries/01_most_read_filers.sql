-- Whose filings are read the most. CIK is the SEC's company identifier; the log does not carry names.
SELECT cik, count() AS requests, uniqExact(ip) AS clients, uniqExact(accession) AS filings
FROM datasets.edgar_logs
GROUP BY cik
ORDER BY requests DESC
LIMIT 30;
