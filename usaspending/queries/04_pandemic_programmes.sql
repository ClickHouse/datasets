-- Fiscal year 2020 in federal assistance: the programmes (Assistance Listings, formerly CFDA)
-- that obligated the most: Social Security, Medicaid and Medicare as every year, then the
-- pandemic's Coronavirus Relief Fund and the programmes after it. Loans - the Paycheck
-- Protection Program among them - count only their subsidy cost in federal_action_obligation and
-- their face value in face_value_of_loan.
SELECT
    cfda_number,
    any(cfda_title) AS programme,
    round(sum(federal_action_obligation) / 1e9, 1) AS billion_usd,
    round(sum(face_value_of_loan) / 1e9, 1) AS loan_face_value_billion_usd,
    count() AS transactions
FROM datasets.usaspending_assistance
WHERE action_date_fiscal_year = 2020
GROUP BY cfda_number
ORDER BY billion_usd DESC
LIMIT 1000
