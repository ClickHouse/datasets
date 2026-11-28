-- Reading lists made by Open Library's users: a name, a description and the things on it.
--
-- A seed is a work, an edition or an author key, or a subject ('subject:fiction'). The usernames
-- in `owner` are the public profile paths shown on the site.
ATTACH TABLE datasets.openlibrary_lists UUID '5e12ab74-d57d-5a33-ab4d-39e23dbb3d9a'
(
    key String COMMENT '/people/<user>/lists/OL...L',
    owner String COMMENT '/people/<user>; empty for the few lists outside a user',
    name String,
    description String,
    seeds Array(String),
    revision UInt32,
    created Nullable(DateTime64(6)),
    modified DateTime64(6),
    doc String CODEC(ZSTD(3)) COMMENT 'The whole record from the dump, as JSON'
)
ENGINE = MergeTree
ORDER BY key
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
