-- The Wikidata entities Open Library links its authors to, as Open Library last fetched them:
-- the full entity JSON (labels, descriptions, statements, sitelinks), CC0 like the rest. Join from
-- openlibrary_authors on `remote_ids['wikidata'] = qid`. The complete Wikidata is the wikidata
-- dataset; this is the slice Open Library uses, at the moment it used it. The JSON is in the
-- Wikibase REST API's shape - `statements` and `value.content` - not the classic dump's `claims`.
ATTACH TABLE datasets.openlibrary_wikidata UUID '87bd6f7a-3f94-5619-9170-1cc61c30d142'
(
    qid String COMMENT 'Q554341',
    updated DateTime64(6) COMMENT 'When Open Library fetched the entity',
    doc String CODEC(ZSTD(3)) COMMENT 'The Wikidata entity, as JSON'
)
ENGINE = MergeTree
ORDER BY qid
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
