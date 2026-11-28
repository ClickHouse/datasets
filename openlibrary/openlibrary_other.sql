-- Everything else in the Open Library database that is not a book, an author, a list, a
-- redirect or a delete: subject pages (most of it), series, languages, libraries, tags, site
-- pages, templates, macros and translations. 26 types; `type` says which.
ATTACH TABLE datasets.openlibrary_other UUID '806bc021-ffb1-5674-87f2-a6ac9625fdaa'
(
    type LowCardinality(String) COMMENT '/type/subject, /type/series, /type/language, /type/page...',
    key String,
    revision UInt32,
    created Nullable(DateTime64(6)),
    modified DateTime64(6),
    doc String CODEC(ZSTD(3)) COMMENT 'The whole record from the dump, as JSON'
)
ENGINE = MergeTree
ORDER BY (type, key)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
