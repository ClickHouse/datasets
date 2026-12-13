-- What the latest run could not fetch, and why.
--
-- The files are on thousands of hospital websites, and a share of the links in their own
-- cms-hpt.txt files are dead (404), behind a bot wall (403), or slow enough to time out (0).
-- That part of the published data is missing from this dataset; this is where it is listed.
SELECT
    http_status,
    if(error = '', '', substring(error, 1, 60)) AS error,
    count() AS files,
    any(url) AS example
FROM hospital_prices_fetches
WHERE run_date = (SELECT max(run_date) FROM hospital_prices_fetches)
GROUP BY http_status, error
ORDER BY files DESC
LIMIT 1000;
