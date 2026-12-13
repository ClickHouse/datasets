-- The UK companies that control the most other UK companies, following corporate PSC records
-- to the parent's own entry on the register. A corporate PSC on the UK register gives its
-- company number in registration_number; joined back to the company snapshot it names the
-- parent properly and says what it is. Three kinds of group lead: the housebuilders (Barratt's
-- BDW, Persimmon, Bellway, Vistry, Taylor Wimpey, Redrow), which hold a company per development;
-- franchise-style partnerships (Specsavers, the Companion Care and IVC vet practices), where each
-- branch is a company half-owned by the group; and the corporate service providers and nominees
-- (CSC, Nomina, D & A Nominees) that hold shares on behalf of others - a PSC that is not the
-- ultimate owner at all, only the next link.
--
-- Registration numbers are typed by whoever filed, so they are normalised to eight characters
-- (leading zeros restored for England and Wales numbers).
WITH
    if(match(registration_number, '^[0-9]{1,8}$'), leftPad(registration_number, 8, '0'), upper(registration_number)) AS parent_number
SELECT
    parent_number,
    any(c.company_name) AS parent_name,
    any(c.sic_codes) AS parent_sic,
    uniqExact(p.company_number) AS subsidiaries
FROM companies_house_psc AS p
JOIN companies_house_companies AS c ON c.company_number = parent_number
WHERE p.kind = 'corporate-entity-person-with-significant-control'
  AND p.ceased_on IS NULL
  AND p.registration_number != ''
GROUP BY parent_number
ORDER BY subsidiaries DESC
LIMIT 1000;
