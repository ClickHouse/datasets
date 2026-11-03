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
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (dataset, name)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
