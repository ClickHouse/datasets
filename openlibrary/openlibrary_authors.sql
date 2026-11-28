-- Every author in Open Library - people and organisations credited with a work or an edition.
--
-- Dates of birth and death are free text as entered ('1775', '16 December 1775', 'ca. 1600').
-- remote_ids links an author to Wikidata, VIAF, ISNI, the Library of Congress name authority and
-- others; the Wikidata entities themselves are in openlibrary_wikidata.
ATTACH TABLE datasets.openlibrary_authors UUID 'ec56acc3-fb82-5f70-9e67-10cfeb614f5a'
(
    key String COMMENT '/authors/OL...A',
    revision UInt32,
    created Nullable(DateTime64(6)) COMMENT 'NULL for about a third, imported before Open Library recorded it',
    modified DateTime64(6),
    name String,
    personal_name String,
    fuller_name String,
    alternate_names Array(String),
    title String COMMENT 'An honorific or title: "Sir", "Dr."',
    birth_date String COMMENT 'As entered',
    death_date String COMMENT 'As entered',
    date String COMMENT 'A date range as entered, for authors recorded that way',
    entity_type LowCardinality(String) COMMENT 'person, org or event, where set',
    bio String,
    remote_ids Map(String, String) COMMENT 'Identifiers elsewhere: wikidata, viaf, isni, lc_naf, goodreads...',
    photos Array(Int64) COMMENT 'Photo ids: https://covers.openlibrary.org/a/id/<id>-L.jpg',
    source_records Array(String),
    doc String CODEC(ZSTD(3)) COMMENT 'The whole record from the dump, as JSON'
)
ENGINE = MergeTree
ORDER BY key
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
