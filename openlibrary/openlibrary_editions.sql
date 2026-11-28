-- Every edition in Open Library: one row per published form of a book - a particular printing,
-- binding, translation or reissue - with its ISBNs, publisher, date, page count and the work it is
-- an edition of. About 55 million of them.
--
-- An edition belongs to a work (`works`, usually one key) and the work is what people mean by "a
-- book": Pride and Prejudice is one work with thousands of editions. Join to openlibrary_works on
-- `works[1] = openlibrary_works.key`, and to openlibrary_authors through `authors`.
--
-- Two layers, as in openfoodfacts: the typed columns are the fields people query, named as Open
-- Library names them; `doc` is the record exactly as the dump has it, for the sixty-odd fields
-- that are not columns (table_of_contents, contributors' roles, weight, dimensions, classifications,
-- links...). Query it with JSONExtract*.
--
-- The fields are free text entered by people and by forty bulk imports over eighteen years, and
-- read like it: `publish_date` is whatever the source said ('1997', 'February 27, 1997',
-- '[c1985]'), so `publish_year` is the first plausible four-digit year in it, NULL when there is
-- none. ISBNs are as entered - mostly without hyphens, occasionally with.
--
-- `key` is the record's path on the site: https://openlibrary.org/books/OL10000008M.
ATTACH TABLE datasets.openlibrary_editions UUID 'df0a6568-18a1-5eac-b690-b1908269bcbc'
(
    key String COMMENT '/books/OL...M',
    revision UInt32 COMMENT 'How many times the record has been saved',
    created Nullable(DateTime64(6)) COMMENT 'When the record was created; NULL for a few dozen early imports that do not say',
    modified DateTime64(6) COMMENT 'The last edit',
    title String,
    subtitle String,
    full_title String,
    by_statement String COMMENT 'The statement of responsibility as printed: "by Jane Austen ; illustrated by ..."',
    edition_name String COMMENT '"2nd ed.", "Large print edition"',
    authors Array(String) COMMENT 'Author keys, /authors/OL...A',
    works Array(String) COMMENT 'The work(s) this is an edition of, /works/OL...W',
    contributions Array(String) COMMENT 'Other contributors as free text',
    publishers Array(String),
    publish_places Array(String),
    publish_country LowCardinality(String) COMMENT 'MARC country code, e.g. nyu, enk',
    publish_date String COMMENT 'As entered',
    publish_year Nullable(UInt16) COMMENT 'The first year 1000-2099 in publish_date',
    number_of_pages Nullable(UInt32),
    pagination String COMMENT 'As entered: "xii, 345 p."',
    physical_format LowCardinality(String) COMMENT 'Paperback, Hardcover, Microform, E-book...',
    languages Array(LowCardinality(String)) COMMENT 'MARC language codes: eng, fre, ger',
    subjects Array(String),
    series Array(String),
    isbn_10 Array(String),
    isbn_13 Array(String),
    lccn Array(String) COMMENT 'Library of Congress control numbers',
    oclc_numbers Array(String) COMMENT 'WorldCat numbers',
    lc_classifications Array(String),
    dewey_decimal_class Array(String),
    identifiers Map(String, Array(String)) COMMENT 'Other identifiers by scheme: goodreads, librarything, amazon, google...',
    covers Array(Int64) COMMENT 'Cover ids: https://covers.openlibrary.org/b/id/<id>-L.jpg',
    ocaid String COMMENT 'The Internet Archive item holding a scan of this edition, if any: https://archive.org/details/<ocaid>',
    source_records Array(String) COMMENT 'Where the record came from: marc:..., amazon:..., ia:..., bwb:...',
    description String,
    notes String,
    doc String CODEC(ZSTD(3)) COMMENT 'The whole record from the dump, as JSON',

    INDEX isbn_13_idx isbn_13 TYPE bloom_filter GRANULARITY 1,
    INDEX isbn_10_idx isbn_10 TYPE bloom_filter GRANULARITY 1,
    INDEX works_idx works TYPE bloom_filter GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY key
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
