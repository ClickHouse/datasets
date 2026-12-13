-- The biggest federal contractors of a fiscal year, by parent company: obligations summed over
-- every contract transaction (de-obligations are negative and net out), with the number of
-- agencies buying from each.
SELECT
    recipient_parent_name,
    sum(federal_action_obligation) AS obligated_usd,
    uniqExact(awarding_agency_code) AS agencies,
    count() AS transactions
FROM datasets.usaspending_contracts
WHERE action_date_fiscal_year = 2025
GROUP BY recipient_parent_name
ORDER BY obligated_usd DESC
LIMIT 1000
