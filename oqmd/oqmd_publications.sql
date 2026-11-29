-- The literature references of the ICSD structures (entries.reference_id, structures.reference_id).
--
-- A faithful copy of the `publications` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. Licence: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_publications UUID 'f103fb86-bd65-5ffd-a7ea-a73351787b50'
(
    id Int32,
    journal_id Nullable(Int32),
    title Nullable(String),
    page_first Nullable(Int32),
    page_last Nullable(Int32),
    year Nullable(Int32),
    volume Nullable(Int32)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
