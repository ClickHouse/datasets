-- Following one person through the register: every firm Paul Manafort filed a short form for,
-- and the countries each of those firms reported representing. The same person appears under
-- slightly different spellings, and nothing but the name links them.
SELECT
    s.first_name,
    s.registrant_name,
    s.short_form_date,
    s.short_form_termination_date,
    groupUniqArray(f.country) AS countries
FROM datasets.fara_short_forms AS s
LEFT JOIN datasets.fara_foreign_principals AS f USING (registration_number)
WHERE s.last_name = 'Manafort'
GROUP BY s.first_name, s.registrant_name, s.short_form_date, s.short_form_termination_date
ORDER BY s.short_form_date
