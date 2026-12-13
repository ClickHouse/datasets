-- Douglas Adams as Wikidata holds him: every statement, with the property and the value resolved
-- to their English labels.
--
-- This is the entity page of wikidata.org, in SQL. The two joins are the whole trick - one to
-- turn `P569` into "date of birth", one to turn `Q145` into "United Kingdom" - and the
-- `multiIf` is because a value is only sometimes an entity: a date, a string or a quantity has
-- no label to look up.
--
-- `rank` matters here. Adams has several values for some properties and `preferred` marks the
-- one to believe; `deprecated`, if any, marks one that is known to be wrong.
SELECT c.property AS property,
       p.label AS about,
       multiIf(c.value_type = 'wikibase-entityid', concat(v.label, ' (', c.value, ')'),
               c.value_type = 'time', substring(c.value, 2, 10),
               c.value) AS value,
       c.rank AS rank,
       c.qualifier_count AS quals,
       c.reference_count AS refs
FROM wikidata_claims AS c
INNER JOIN wikidata_entities AS p ON c.property = p.id
LEFT JOIN wikidata_entities AS v ON c.value = v.id
WHERE c.entity = 'Q42'
ORDER BY c.statement
LIMIT 1000;
