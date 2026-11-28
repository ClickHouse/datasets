-- Records that were merged into another: a duplicate author, work or edition whose key now
-- forwards to the one that was kept. A key found in an old link, an external dataset or another
-- table's `authors`/`works` array that is missing from the main tables is often here.
ATTACH TABLE datasets.openlibrary_redirects UUID '913ba16a-f1a5-5844-805c-fd37ddff5dde'
(
    key String COMMENT 'The retired key',
    location String COMMENT 'The key it forwards to; itself possibly a redirect',
    revision UInt32,
    created Nullable(DateTime64(6)),
    modified DateTime64(6) COMMENT 'When the redirect was made'
)
ENGINE = MergeTree
ORDER BY key
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
