-- The FHIR servers providers have registered, by host. Since the 21st Century Cures Act rules,
-- CMS asks providers to list the FHIR endpoint at which their records can be requested, and the
-- host names give away the software behind them: most of the large ones are Epic - either on
-- the health system's own domain or on Epic's hosting (epichosted.com).
SELECT
    lower(domain(endpoint)) AS host,
    uniqExact(npi) AS npis,
    uniqExactIf(affiliation_legal_business_name, affiliation_legal_business_name != '') AS affiliated_organizations,
    anyIf(affiliation_legal_business_name, affiliation_legal_business_name != '') AS for_example,
    host LIKE '%epic%' AS looks_like_epic
FROM nppes_endpoints
WHERE endpoint_type = 'FHIR' AND domain(endpoint) != ''
GROUP BY host
ORDER BY npis DESC
LIMIT 1000;
