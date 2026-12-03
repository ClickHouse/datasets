-- One row per table of every dataset, with the exact statement that attaches it.
--
-- The website shows a ready-to-paste ATTACH for each table, and it has to be the real one -
-- the same inline, anonymous, read-only disk that lib/publish.sh writes into the published
-- database. So it is generated here from the dataset's own .sql file by the same substitution
-- publish.sh performs, rather than read back from a server, which would make the site depend on
-- a reader having already loaded the table.
--
--     SELECT dataset, name, attach_sql FROM datasets.site_tables WHERE dataset = 'cve'
ATTACH TABLE datasets.site_tables UUID 'e195105b-2ed4-50d2-a93c-00fc467a652b'
(
    dataset String,
    name String,
    attach_sql String COMMENT 'ATTACH TABLE ... with the public disk inlined',
    -- Sizes are recorded here because a reader cannot see them. The published database is
    -- attached with lazy_load_tables = true, so system.tables.total_rows is NULL for every table
    -- nobody has touched yet - 515 of 519 of them - and a page that trusted it showed zeroes.
    -- These are measured on the writer when the metadata is refreshed; the site prefers a live
    -- figure where the reader happens to have one and falls back to these.
    rows UInt64,
    bytes UInt64 COMMENT 'on disk, compressed',
    bytes_uncompressed UInt64,
    -- The ReplacingMergeTree version, and it has to default to now(): site_refresh
    -- names only the extracted columns in its INSERT, so without a default every row
    -- arrived with 1970-01-01 and every version was equal. Which row FINAL then kept
    -- was arbitrary, and a re-run could leave the old one standing - edited tags did
    -- not reach the site.
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (dataset, name)
SETTINGS disk = 'datasets', refresh_parts_interval = 300,
    -- The prune is a DELETE mutation, which by default waits for 20 free merge slots; on a busy
    -- writer that was 40 minutes and a failed populate (2026-12-03). These tables are tiny.
    number_of_free_entries_in_pool_to_execute_mutation = 0;
