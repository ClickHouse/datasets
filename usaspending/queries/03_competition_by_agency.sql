-- How much of each agency's contract money was not competed: the share of obligations on new
-- awards (action type A, or no type on older records) whose extent of competition is "not
-- competed" (code C) or "not available for competition" (code B).
SELECT
    awarding_agency_name,
    round(sum(federal_action_obligation) / 1e9, 1) AS billion_usd,
    round(sumIf(federal_action_obligation, extent_competed_code IN ('B', 'C'))
          / sum(federal_action_obligation) * 100, 1) AS pct_not_competed
FROM datasets.usaspending_contracts
WHERE action_date_fiscal_year = 2024 AND action_type_code IN ('A', '')
GROUP BY awarding_agency_name
HAVING billion_usd > 1
ORDER BY billion_usd DESC
LIMIT 1000
