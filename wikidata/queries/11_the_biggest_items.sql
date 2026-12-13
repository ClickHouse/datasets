-- The hundred items Wikidata knows the most about, by number of statements.
--
-- Near the top are the countries and the largest cities, as expected, and beside them things
-- that are not encyclopaedic at all: a chemical compound with a thousand database identifiers,
-- a protein with a statement per cross-reference. The size of an item measures how many
-- catalogues it has been matched to, which is a different quantity from how important it is.
--
-- `statements` is written from the dump itself, so this costs one scan of a 124-million-row
-- table and never touches the 1.5 billion in `wikidata_claims`.
SELECT id, label, description, statements, sitelinks, labels, modified
FROM wikidata_entities
WHERE type = 'item'
ORDER BY statements DESC
LIMIT 1000;
