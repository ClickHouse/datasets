-- Is paying cash cheaper than the insured rate?
--
-- For common outpatient services, the hospital's discounted cash price against the median of its
-- own negotiated rates for the same item - the same code, description and setting in the same
-- file, which in a tall CSV is many lines and in a wide one is one. A share above 50% means that, at most
-- hospitals, an uninsured patient paying cash is quoted less than the typical insurer pays -
-- which is one of the findings price transparency was meant to make visible.
WITH current AS (
    SELECT file_id FROM hospital_prices_files
    WHERE sha256 IN (
        SELECT argMax(sha256, fetched_at) FROM hospital_prices_fetches
        WHERE run_date = (SELECT max(run_date) FROM hospital_prices_fetches) AND sha256 != ''
        GROUP BY url)
),
lines AS (
    SELECT file_id, code, description, setting,
           any(discounted_cash) AS cash, median(negotiated_dollar) AS insured
    FROM hospital_prices_charges
    WHERE code_type = 'CPT'
      AND code IN ('80053', '85025', '71046', '93000', '74177', '70450', '99283', '36415', '81001', '76700')
      AND negotiated_dollar BETWEEN 0.01 AND 100000
      AND file_id IN current
    GROUP BY file_id, code, description, setting
    HAVING cash > 0
)
SELECT
    code,
    any(description) AS example_description,
    count() AS hospital_lines,
    round(median(cash)) AS median_cash,
    round(median(insured)) AS median_insured,
    round(100 * countIf(cash < insured) / count(), 1) AS pct_cash_cheaper
FROM lines
GROUP BY code
ORDER BY hospital_lines DESC;
