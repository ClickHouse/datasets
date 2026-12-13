-- The largest institutional holders of Nvidia (CUSIP 67066G104) at the newest quarter-end whose
-- 13F reports are all in - managers have 45 days after the quarter to file - with their position
-- a year earlier.
--
-- value_usd, not value: the market value column switched from thousands of dollars to dollars on
-- 2023-01-03, and value_usd is dollars on both sides. Only original 13F-HR reports and the shares
-- themselves are counted (put_call empty), not amendments, puts or calls.
WITH
    (SELECT max(period_of_report) FROM sec_edgar_13f_submissions
     WHERE period_of_report <= today() - 60 AND submission_type = '13F-HR') AS q,
    q - INTERVAL 1 YEAR AS q_ago
SELECT
    h.cik,
    any(c.name) AS manager,
    round(sumIf(h.value_usd, h.period_of_report = q) / 1e9, 2) AS billion_usd,
    round(sumIf(h.shares_or_principal, h.period_of_report = q) / 1e6, 1) AS million_shares,
    round(sumIf(h.shares_or_principal, h.period_of_report = q_ago) / 1e6, 1) AS million_shares_a_year_before
FROM sec_edgar_13f_holdings AS h
LEFT JOIN sec_edgar_companies AS c ON c.cik = h.cik
WHERE h.cusip = '67066G104'
  AND h.period_of_report IN (q, q_ago)
  AND h.submission_type = '13F-HR'
  AND h.put_call = ''
GROUP BY h.cik
ORDER BY billion_usd DESC
LIMIT 1000;
