-- The example queries of every dataset, as the website runs them.
--
-- One row per file in <dataset>/queries/. `title` is the first comment line, `note` the rest of
-- the leading comment block, and `sql` the statement itself - split that way so the site can show
-- the explanation above the editor and send only the SQL to the server.
--
--     SELECT dataset, title FROM datasets.site_queries ORDER BY dataset, seq
ATTACH TABLE datasets.site_queries UUID '96a0153f-c130-50dc-9e97-a5d0c7efd1b4'
(
    dataset String,
    seq UInt16 COMMENT 'Order within the dataset, from the filename''s numeric prefix',
    file String,
    title String COMMENT 'First line of the leading comment',
    note String COMMENT 'The rest of the leading comment, as markdown',
    sql String COMMENT 'The statement, with the leading comment removed',
    -- The ReplacingMergeTree version, and it has to default to now(): site_refresh
    -- names only the extracted columns in its INSERT, so without a default every row
    -- arrived with 1970-01-01 and every version was equal. Which row FINAL then kept
    -- was arbitrary, and a re-run could leave the old one standing - edited tags did
    -- not reach the site.
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (dataset, seq, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 300,
    -- The prune is a DELETE mutation, which by default waits for 20 free merge slots; on a busy
    -- writer that was 40 minutes and a failed populate (2026-12-03). These tables are tiny.
    number_of_free_entries_in_pool_to_execute_mutation = 0;
