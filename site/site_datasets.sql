-- One row per dataset in the collection: what it is, what it is about, and how it is kept.
--
-- This is the metadata behind the website, and it is loaded from the repository itself rather
-- than written by hand - the title and README come out of each dataset's own README.md, the
-- table list out of its .sql files, the update cadence out of its update script's header. Refill
-- it and the site is up to date.
--
--     SELECT name, tags, title FROM datasets.site_datasets WHERE has(tags, 'geo') ORDER BY name
--
-- SIZES ARE NOT HERE ON PURPOSE. Rows and bytes change every hour and would be stale the moment
-- they were written; the site reads them live from system.tables, which is exact and free.
ATTACH TABLE datasets.site_datasets UUID '72452724-40fa-5db3-9d74-6a3f78a225be'
(
    name String COMMENT 'Directory name, and the URL path: /dataset/<name>',
    title String COMMENT 'First heading of the README, without the leading #',
    summary String COMMENT 'The first paragraph, for the list page',
    readme String COMMENT 'The whole README.md, as markdown',
    tags Array(LowCardinality(String)) COMMENT 'Subject tags, from site/tags.tsv',
    tables Array(String) COMMENT 'Table names, from the dataset''s .sql files',
    update_mode LowCardinality(String) COMMENT 'static, cron or daemon',
    schedule String COMMENT 'The cron expression, where there is one',
    licence String COMMENT 'Name of the LICENCE file in the dataset, where it has one',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
