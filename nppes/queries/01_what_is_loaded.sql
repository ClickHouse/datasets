-- What is loaded: NPIs issued per year since NPPES opened in May 2005, split into individuals
-- and organisations, and how many of each year's NPIs have since been deactivated.
--
-- 2006-2007 is the rush before the NPI became mandatory for billing (May 2007, a year later for
-- small plans). Since then the registry has grown by 300,000-500,000 NPIs a year. A deactivated
-- NPI keeps nothing but its deactivation date, so it has no entity type and no enumeration date;
-- those are the last row.
SELECT
    toYear(enumeration_date) AS year,
    count() AS npis,
    countIf(entity_type = 'Individual') AS individuals,
    countIf(entity_type = 'Organization') AS organizations,
    countIf(reactivation_date IS NOT NULL) AS reactivated
FROM nppes_providers
GROUP BY year
ORDER BY year;
