-- Where the people who control UK companies live, outside the UK itself. Current individual PSCs
-- by country of residence, with the companies they control and the most common nationality
-- among them - usually the country's own, but not in the Gulf: the commonest nationality among
-- PSCs resident in the UAE is British. The top of the list is not the US or Europe but China,
-- the Philippines and Pakistan, nearly all sole owners (the last column): a UK company can be
-- incorporated online, cheaply, with no UK presence, and very large numbers of one-person
-- companies are registered that way from abroad.
--
-- Country of residence is free text as filed, so the UK appears under several spellings
-- (England, United Kingdom, Scotland, Wales, Northern Ireland), all excluded here.
SELECT
    country_of_residence,
    count() AS psc_records,
    uniqExact(company_number) AS companies,
    topK(1)(nationality)[1] AS most_common_nationality,
    round(countIf(arrayExists(n -> n LIKE 'ownership-of-shares-75-to-100%', natures_of_control)) / count(), 2) AS share_owning_75_plus
FROM companies_house_psc
WHERE kind = 'individual-person-with-significant-control'
  AND ceased_on IS NULL
  AND country_of_residence NOT IN ('', 'England', 'United Kingdom', 'Scotland', 'Wales', 'Northern Ireland',
                                   'UK', 'Great Britain', 'England & Wales')
GROUP BY country_of_residence
ORDER BY companies DESC
LIMIT 1000;
