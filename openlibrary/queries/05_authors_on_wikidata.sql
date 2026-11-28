-- Open Library authors joined to their Wikidata entities: birth year, country of citizenship and
-- the English description.
--
-- remote_ids['wikidata'] links an author to an entity in openlibrary_wikidata. Open Library
-- caches entities in the Wikibase REST API's shape, not the classic dump's: `statements` rather
-- than `claims`, and `value.content` rather than `mainsnak.datavalue.value`. P569 is the date of
-- birth, P27 the country of citizenship, and the first statement is the preferred one more often
-- than not.
SELECT
    a.name,
    w.qid,
    toYear(parseDateTime64BestEffortOrNull(trimLeft(
        JSONExtractString(w.doc, 'statements', 'P569', 1, 'value', 'content', 'time'), '+'), 0)) AS born,
    JSONExtractString(w.doc, 'statements', 'P27', 1, 'value', 'content') AS citizenship,
    JSONExtractString(w.doc, 'descriptions', 'en') AS description
FROM openlibrary_authors AS a
INNER JOIN openlibrary_wikidata AS w ON w.qid = a.remote_ids['wikidata']
WHERE a.name IN ('Leo Tolstoy', 'Jane Austen', 'Mark Twain', 'Fyodor Dostoyevsky', 'Virginia Woolf')
ORDER BY born;
