-- Keywords, holds and phase-space tags attached to entries (via oqmd_entries_meta_data) and calculations.
--
-- A faithful copy of the `meta_data` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. License: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_meta_data UUID 'ef5d199b-f47a-5b36-8a1e-e06eeffb076f'
(
    id Int32,
    type String,
    value Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
