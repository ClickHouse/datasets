-- Where Wikidata's two billion citations actually point.
--
-- A reference block is one source and its snaks are the fields of that citation. Grouping by
-- the property used says what kind of sourcing the project runs on, and the answer is sobering:
-- `P143` "imported from Wikimedia project" dominates, which means a bot copied the claim out of
-- a Wikipedia infobox - and that infobox may itself have been filled from Wikidata.
--
-- `P248` "stated in" and `P854` "reference URL" are the ones that point outside the movement.
-- The ratio between them and P143 is the honest measure of how much of Wikidata is independently
-- sourced.
SELECT r.property AS property,
       e.label AS name,
       count() AS snaks,
       uniqExact((r.entity, r.statement)) AS statements,
       round(100 * count() / (SELECT count() FROM wikidata_references), 2) AS pct
FROM wikidata_references AS r
INNER JOIN wikidata_entities AS e ON r.property = e.id
GROUP BY property, name
ORDER BY snaks DESC
LIMIT 1000;
