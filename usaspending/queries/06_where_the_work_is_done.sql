-- Where federal contract work is performed: obligations by place-of-performance state in a fiscal
-- year, and how much of it goes to contractors based in the same state. Washington DC stands out:
-- most of the work done there is bought from firms registered elsewhere.
SELECT
    primary_place_of_performance_state_code AS state,
    round(sum(federal_action_obligation) / 1e9, 1) AS performed_billion_usd,
    round(sumIf(federal_action_obligation, recipient_state_code = primary_place_of_performance_state_code)
          / sum(federal_action_obligation) * 100) AS pct_by_contractors_in_state
FROM datasets.usaspending_contracts
WHERE action_date_fiscal_year = 2024 AND primary_place_of_performance_country_code = 'USA'
GROUP BY state
ORDER BY performed_billion_usd DESC
LIMIT 1000
