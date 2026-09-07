-- The domains, which the dataset's own documentation warns about: some are free email providers, some
-- are shared hosts, and a domain appearing under many companies usually means one of those.
SELECT
    website,
    count() AS companies,
    groupArray(3)(name) AS examples
FROM datasets.companies
WHERE notEmpty(website)
GROUP BY website
ORDER BY companies DESC
LIMIT 30;
