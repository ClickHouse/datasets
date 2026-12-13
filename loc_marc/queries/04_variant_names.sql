-- The people with the most variant forms of their name in the LC name authority file.
--
-- A name authority record fixes one form - the heading - and lists every other form a cataloguer
-- has met in print as a "see from" reference: transliterations, pseudonyms, maiden names, the
-- same name in a dozen scripts. The leaders are rabbis, philosophers and writers published in
-- many alphabets.
--
-- People, not their works: a name/title heading ('Bach, Johann Sebastian, 1685-1750. Organ
-- music') has a $t in its 100 field. That test reads `fields`, the heaviest column, so it runs
-- only over the few hundred candidates picked by the light columns first.
SELECT heading, variants, some_of_them
FROM (
    SELECT heading, length(see_from) AS variants, arraySlice(see_from, 1, 6) AS some_of_them, control_number
    FROM loc_marc_authorities
    WHERE collection = 'Names' AND heading_type = 'personal'
    ORDER BY variants DESC
    LIMIT 300)
WHERE control_number IN (
    SELECT control_number FROM loc_marc_authorities
    WHERE collection = 'Names'
      AND control_number IN (SELECT control_number FROM loc_marc_authorities
                             WHERE collection = 'Names' AND heading_type = 'personal'
                             ORDER BY length(see_from) DESC LIMIT 300)
      AND NOT arrayExists(f -> f.tag = '100' AND arrayExists(s -> s.code = 't', f.subfields), fields))
ORDER BY variants DESC
LIMIT 1000;
