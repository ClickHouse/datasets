-- The collection of all datasets as one Atomic database.
-- Table metadata and table data live on the same plain_rewritable disk (R2 prefix `db/`).
-- The disk named `datasets` must be defined in the server configuration
-- (infra/writer for the read-write side, infra/reader for third-party read-only use).
ATTACH DATABASE IF NOT EXISTS datasets
UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8'
ENGINE = Atomic
SETTINGS disk = 'datasets';
