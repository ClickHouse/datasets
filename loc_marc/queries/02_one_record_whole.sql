-- One catalogue record, field by field, as a cataloguer sees it.
--
-- The typed columns are a convenience; `fields` is the record. ARRAY JOIN turns it back into the
-- familiar layout - tag, two indicators, then $-prefixed subfields. This is the first edition of
-- Moby-Dick in LC's catalogue, found by title and date.
SELECT
    f.tag AS tag,
    f.ind1 || f.ind2 AS ind,
    arrayStringConcat(arrayMap(s -> if(s.code = '', s.value, '$' || s.code || ' ' || s.value), f.subfields), ' ') AS content
FROM loc_marc_bibliographic
ARRAY JOIN fields AS f
WHERE control_number = (
    SELECT control_number FROM loc_marc_bibliographic
    WHERE collection = 'BooksAll' AND title ILIKE 'Moby-Dick%' AND year = 1851
    ORDER BY length(fields) DESC LIMIT 1)
  AND collection = 'BooksAll';
