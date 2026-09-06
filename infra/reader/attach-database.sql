-- The whole collection as one Atomic database, for a third-party reader.
--
-- The database's own metadata lives on the bucket prefix `db/`, which is what the disk below points at;
-- each table inside it carries its own disk, pointing at that dataset's prefix. Nothing has to be
-- declared in a configuration file, and `lazy_load_tables` means attaching the database reads only the
-- handful of objects that describe it - a dataset's storage is opened when one of its tables is first
-- queried, and never for the datasets you do not touch.
ATTACH DATABASE IF NOT EXISTS datasets
UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8'
ENGINE = Atomic
SETTINGS disk = __DATABASE_DISK__, lazy_load_tables = true;
