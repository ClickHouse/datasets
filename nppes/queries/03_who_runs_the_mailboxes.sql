-- Who runs American health care's secure email. Direct is the messaging network EHRs use to
-- send referrals and records between providers, and a Direct address lives on the domain of
-- whoever hosts the mailbox - an EHR vendor (athenahealth, Cerner, eClinicalWorks, NextGen,
-- Allscripts), a health information service provider such as direct-ci.com, or a
-- large health system that runs its own (Mayo, Advocate Aurora, UPMC). So the domains of the
-- addresses registered in NPPES are a market-share table for clinical messaging.
SELECT
    cutToFirstSignificantSubdomain(splitByChar('@', endpoint)[2]) AS domain,
    count() AS addresses,
    uniqExact(npi) AS npis,
    round(addresses / sum(addresses) OVER (), 3) AS share
FROM nppes_endpoints
WHERE endpoint_type = 'DIRECT' AND position(endpoint, '@') > 0
GROUP BY domain
ORDER BY addresses DESC
LIMIT 1000;
