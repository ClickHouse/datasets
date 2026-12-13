-- Where the companies that control UK companies are registered, outside the UK. A corporate PSC
-- carries the register it is on, so this is the map of UK companies' foreign parents: the US,
-- Switzerland, Ireland, France and Germany for ordinary multinationals, and the Crown
-- Dependencies - Jersey, the Isle of Man, Guernsey - well above their size.
--
-- place_registered and country_registered are free text as filed, so one country appears under
-- several spellings (United States, Usa, Delaware); grouped on country_registered where filled.
SELECT
    if(country_registered != '', country_registered, place_registered) AS registered_in,
    count() AS corporate_psc_records,
    uniqExact(company_number) AS uk_companies_controlled,
    uniqExact(lower(name)) AS distinct_parents,
    topK(3)(legal_form) AS legal_forms
FROM companies_house_psc
WHERE kind = 'corporate-entity-person-with-significant-control'
  AND ceased_on IS NULL
  AND lower(if(country_registered != '', country_registered, place_registered)) NOT IN
      ('', 'england', 'england and wales', 'england & wales', 'united kingdom', 'uk', 'scotland', 'wales',
       'northern ireland', 'companies house', 'great britain', 'england & wales, united kingdom', 'gbr')
GROUP BY registered_in
ORDER BY uk_companies_controlled DESC
LIMIT 1000;
