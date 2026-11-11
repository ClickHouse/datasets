-- What Commons says its pictures depict, resolved through Wikidata.
--
-- `P180` is the structured-data property for "depicts", and its value is a Wikidata Q-id - so
-- this query crosses two datasets: the statement comes from Commons, the name of the thing
-- depicted from `wikidata_entities`.
--
-- It is also the sparsest thing on Commons. Fewer than a tenth of files have ever been told
-- what they show, and the ones that have are skewed towards whatever a structured-data
-- campaign went through: heritage monuments, herbarium specimens, museum collections.
SELECT s.value AS item,
       w.label AS depicts,
       w.description AS description,
       count() AS files
FROM commons_statements AS s
INNER JOIN datasets.wikidata_entities AS w ON s.value = w.id
WHERE s.property = 'P180' AND s.snaktype = 'value'
GROUP BY item, depicts, description
ORDER BY files DESC
LIMIT 30;
