-- What an MRI of the brain costs, state by state: CPT 70553, with and without contrast.
--
-- One row per state, across every hospital and every payer contract that states a dollar figure
-- for it. The spread inside a state is the point: the 90th percentile is routinely several times
-- the 10th, for the same scan, sometimes in the same building. The gross charge - the list price
-- off the chargemaster - is shown for scale; almost nobody pays it.
--
-- Only the current file of each hospital: the newest content of every URL fetched in the latest
-- run. Older versions of the same file are in the table too, and would count a hospital twice.
WITH current AS (
    SELECT file_id FROM hospital_prices_files
    WHERE sha256 IN (
        SELECT argMax(sha256, fetched_at) FROM hospital_prices_fetches
        WHERE run_date = (SELECT max(run_date) FROM hospital_prices_fetches) AND sha256 != ''
        GROUP BY url)
)
SELECT
    state,
    uniqExact(hospital_name) AS hospitals,
    count() AS contracts,
    round(quantile(0.1)(negotiated_dollar)) AS p10,
    round(median(negotiated_dollar)) AS median,
    round(quantile(0.9)(negotiated_dollar)) AS p90,
    round(median(gross_charge)) AS median_list_price
FROM hospital_prices_charges
WHERE code_type = 'CPT' AND code = '70553'
  AND negotiated_dollar BETWEEN 1 AND 100000   -- 999999999 is a placeholder some hospitals use
  AND file_id IN current
GROUP BY state
HAVING hospitals >= 5
ORDER BY median DESC;
