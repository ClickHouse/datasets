-- One row per dataset in the collection: what it is, what it is about, and how it is kept.
--
-- This is the metadata behind the website, and it is loaded from the repository itself rather
-- than written by hand - the title and README come out of each dataset's own README.md, the
-- table list out of its .sql files, the update cadence out of its update script's header. Refill
-- it and the site is up to date.
--
--     SELECT name, tags, title FROM datasets.site_datasets WHERE has(tags, 'geo') ORDER BY name
--
-- Sizes are not here on purpose. Rows and bytes change every hour and would be stale the moment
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
    licence String COMMENT 'Name of the LICENSE file in the dataset, where it has one',
    -- The ReplacingMergeTree version, and it has to default to now(): site_refresh
    -- names only the extracted columns in its INSERT, so without a default every row
    -- arrived with 1970-01-01 and every version was equal. Which row FINAL then kept
    -- was arbitrary, and a re-run could leave the old one standing - edited tags did
    -- not reach the site.
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 300,
    -- The prune is a DELETE mutation, which by default waits for 20 free merge slots; on a busy
    -- writer that was 40 minutes and a failed populate (2026-12-03). These tables are tiny.
    number_of_free_entries_in_pool_to_execute_mutation = 0;
