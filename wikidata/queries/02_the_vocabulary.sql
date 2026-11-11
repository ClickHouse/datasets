-- The twenty properties that carry the most statements, and what they are.
--
-- The property vocabulary is itself made of entities, so this is a self-join of Wikidata onto
-- itself: group the statements by property, then look the property up in the same table that
-- holds the things the statements are about.
--
-- The answer is mostly bookkeeping. `P31` instance of and `P1476` title are real description;
-- most of the rest are identifiers in somebody else's database - a Wikidata item's main job
-- turns out to be acting as a join key between the world's catalogues.
SELECT c.property AS property,
       e.label AS name,
       e.description AS description,
       count() AS statements,
       uniqExact(c.entity) AS entities
FROM wikidata_claims AS c
INNER JOIN wikidata_entities AS e ON c.property = e.id
GROUP BY property, name, description
ORDER BY statements DESC
LIMIT 20;
