-- Twenty-five years of federal contracts and assistance by awarding agency: the five agencies
-- that obligated the most in each fiscal year, contracts and assistance together: Social Security
-- and HHS (Medicare, Medicaid) dwarf Defense contracting, and FY2020-2021 show the pandemic.
SELECT fiscal_year, agency, round(obligated / 1e9, 1) AS billion_usd
FROM
(
    SELECT action_date_fiscal_year AS fiscal_year, awarding_agency_name AS agency,
           sum(federal_action_obligation) AS obligated
    FROM
    (
        SELECT action_date_fiscal_year, awarding_agency_name, federal_action_obligation
        FROM datasets.usaspending_contracts
        UNION ALL
        SELECT action_date_fiscal_year, awarding_agency_name, federal_action_obligation
        FROM datasets.usaspending_assistance
    )
    GROUP BY fiscal_year, agency
)
ORDER BY fiscal_year, obligated DESC
LIMIT 5 BY fiscal_year
