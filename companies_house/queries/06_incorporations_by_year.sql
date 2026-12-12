-- The live companies on the register by the year they were incorporated, and what kind they
-- are. Most companies are young: incorporation has run at record levels since the late 2010s,
-- and most companies are dissolved within a decade, so the register is dominated by the last
-- few years' cohorts - 2025 alone left 780,000 live companies. The share filing dormant or
-- micro-entity accounts says how many are trading in anything but name; the two latest years
-- show almost none only because their first accounts are not due yet.
SELECT
    toYear(incorporation_date) AS year,
    count() AS live_companies,
    round(countIf(company_category = 'Private Limited Company') / count(), 3) AS private_limited,
    round(countIf(company_category = 'Limited Liability Partnership') / count(), 3) AS llp,
    round(countIf(accounts_category = 'DORMANT') / count(), 3) AS dormant,
    round(countIf(accounts_category = 'MICRO ENTITY') / count(), 3) AS micro_entity
FROM companies_house_companies
WHERE incorporation_date >= '1990-01-01'
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'live_companies';
