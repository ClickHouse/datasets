-- What the 124 million items actually are, by `instance of`.
--
-- The answer surprises people: Wikidata is mostly a bibliography. Scholarly articles imported
-- from PubMed and Crossref outnumber humans several times over, and after them come genes,
-- proteins, chemical compounds and Wikimedia's own internal pages. The encyclopaedic items -
-- people, places, works - are a minority of the rows and almost all of the attention.
--
-- `P31` is "instance of" and an item can have several, so the percentages add to more than 100.
SELECT c.value AS class,
       e.label AS name,
       count() AS items,
       round(100 * count() / (SELECT count() FROM wikidata_entities WHERE type = 'item'), 2) AS pct
FROM wikidata_claims AS c
INNER JOIN wikidata_entities AS e ON c.value = e.id
WHERE c.property = 'P31' AND c.rank != 'deprecated'
GROUP BY class, name
ORDER BY items DESC
LIMIT 1000;
