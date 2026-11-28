-- Open Library authors joined to their Wikidata entities: birth year and country of citizenship.
--
-- remote_ids['wikidata'] links an author to an entity in openlibrary_wikidata; the claims there
-- are Wikidata's JSON. P569 is the date of birth, P27 the country of citizenship.
SELECT
    a.name,
    a.remote_ids['wikidata'] AS qid,
    toYear(parseDateTime64BestEffortOrNull(
        trimLeft(JSONExtractString(w.doc, 'claims', 'P569', 1, 'mainsnak', 'datavalue', 'value', 'time'), '+'), 0)) AS born,
    JSONExtractString(w.doc, 'claims', 'P27', 1, 'mainsnak', 'datavalue', 'value', 'id') AS citizenship,
    JSONExtractString(w.doc, 'labels', 'en') AS label_en
FROM openlibrary_authors AS a
INNER JOIN openlibrary_wikidata AS w ON w.qid = a.remote_ids['wikidata']
WHERE a.name ILIKE '%Tolstoy%' OR a.name ILIKE '%Austen%'
LIMIT 20;
