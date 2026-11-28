-- Every work in Open Library: the book as an abstract thing, independent of any printing - its
-- title, authors, subjects and description. Each has one or more editions in
-- openlibrary_editions (`has(works, key)`), which is where ISBNs, publishers and page counts are.
--
-- `doc` is the record as the dump has it, for the fields that are not columns: excerpts, links,
-- the author roles, genres, the cover edition.
ATTACH TABLE datasets.openlibrary_works UUID '6bdf6fd1-01fb-591d-a91d-28fc8b9e2a25'
(
    key String COMMENT '/works/OL...W',
    revision UInt32,
    created Nullable(DateTime64(6)),
    modified DateTime64(6),
    title String,
    subtitle String,
    authors Array(String) COMMENT 'Author keys, /authors/OL...A',
    subjects Array(String),
    subject_places Array(String),
    subject_people Array(String),
    subject_times Array(String),
    first_publish_date String COMMENT 'As entered; set on a minority of works',
    first_publish_year Nullable(UInt16) COMMENT 'The first year 1000-2099 in first_publish_date',
    description String,
    first_sentence String,
    covers Array(Int64) COMMENT 'Cover ids: https://covers.openlibrary.org/b/id/<id>-L.jpg',
    lc_classifications Array(String),
    dewey_number Array(String),
    doc String CODEC(ZSTD(3)) COMMENT 'The whole record from the dump, as JSON'
)
ENGINE = MergeTree
ORDER BY key
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
