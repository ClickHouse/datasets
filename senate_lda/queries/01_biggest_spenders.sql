-- Who spent the most on federal lobbying in 2025. Each quarterly report counts once, in its last
-- version: an amendment restates the original, so the latest by posting time wins. A firm reports
-- the income it received from the client, an organisation lobbying for itself its own expenses;
-- both are what the client paid for lobbying.
SELECT
    client_name,
    sum(amount) AS reported_usd,
    uniqExact(registrant_id) AS firms
FROM
(
    SELECT
        registrant_id, client_id, filing_period,
        argMax(coalesce(income, expenses), dt_posted) AS amount,
        any(client_name) AS client_name
    FROM datasets.senate_lda_filings FINAL
    WHERE filing_year = 2025 AND filing_type NOT IN ('RR', 'RA')
    GROUP BY registrant_id, client_id, filing_period
)
GROUP BY client_name
ORDER BY reported_usd DESC
LIMIT 1000
