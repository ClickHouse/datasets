-- The collection of all datasets as one Atomic database, for a third-party reader.
-- Table metadata and table data live on the same plain_rewritable disk (R2 prefix `db/`), reachable
-- anonymously; the disk named `datasets` must be defined in the server configuration (config.d/datasets.yaml).
-- lazy_load_tables defers each table until it is first queried, so attaching does not read the part
-- metadata of two hundred tables from object storage to answer a question about one of them.
ATTACH DATABASE IF NOT EXISTS datasets
UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8'
ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
