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
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (dataset, seq, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
