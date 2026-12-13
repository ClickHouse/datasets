-- The same procedure at the same hospital, priced by every insurer it has a contract with.
--
-- MS-DRG 470 is a hip or knee replacement without major complications, paid as one case rate for
-- the whole admission - which makes the negotiated dollars directly comparable. For each hospital
-- with at least ten contracts for it: the cheapest and the dearest payer, and how many times one
-- is the other. Medicare and Medicaid plans are usually at the bottom; the top is a commercial plan.
WITH current AS (
    SELECT file_id FROM hospital_prices_files
    WHERE sha256 IN (
        SELECT argMax(sha256, fetched_at) FROM hospital_prices_fetches
        WHERE run_date = (SELECT max(run_date) FROM hospital_prices_fetches) AND sha256 != ''
        GROUP BY url)
)
SELECT
    hospital_name,
    state,
    count() AS contracts,
    round(min(negotiated_dollar)) AS lowest,
    argMin(payer_name || ' / ' || plan_name, negotiated_dollar) AS lowest_payer,
    round(max(negotiated_dollar)) AS highest,
    argMax(payer_name || ' / ' || plan_name, negotiated_dollar) AS highest_payer,
    round(max(negotiated_dollar) / min(negotiated_dollar), 1) AS ratio
FROM hospital_prices_charges
WHERE code_type = 'MS-DRG' AND code IN ('470', '0470')
  AND methodology = 'case rate'
  AND negotiated_dollar BETWEEN 1000 AND 1000000
  AND file_id IN current
GROUP BY hospital_name, state
HAVING contracts >= 10
ORDER BY ratio DESC
LIMIT 1000;
