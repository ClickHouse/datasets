-- The collection of all datasets as one Atomic database.
-- Table metadata and table data live on the same plain_rewritable disk (R2 prefix `db/`).
-- The disk named `datasets` must be defined in the server configuration (infra/writer).
-- This is the writer's statement, so tables are loaded eagerly: a table that is not loaded does not
-- merge. Readers should use infra/reader/attach-database.sql, which adds lazy_load_tables.
ATTACH DATABASE IF NOT EXISTS datasets
UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8'
ENGINE = Atomic
SETTINGS disk = 'datasets';
