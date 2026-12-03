-- Links oqmd_entries to oqmd_meta_data.
--
-- A faithful copy of the `entries_meta_data` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. License: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_entries_meta_data UUID '527d40b8-8abb-540c-a8b2-3c7b9adb3210'
(
    id Int32,
    entry_id Int32,
    metadata_id Int32
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
