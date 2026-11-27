-- The countries with the most confirmed website blocking, year by year. A measurement is confirmed
-- when the response matched a block page OONI has fingerprinted - a government or ISP notice -
-- so this undercounts blocking that serves no page, but it is never a false positive.
SELECT
    toYear(measurement_start_time) AS year,
    probe_cc,
    countIf(confirmed) AS confirmed_blocks,
    uniqExactIf(domain, confirmed) AS blocked_domains,
    count() AS measurements
FROM ooni_fastpath
WHERE test_name = 'web_connectivity'
GROUP BY year, probe_cc
HAVING confirmed_blocks > 0
ORDER BY year DESC, confirmed_blocks DESC
LIMIT 5 BY year;
