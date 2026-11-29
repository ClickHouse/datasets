-- Journals of oqmd_publications.
--
-- A faithful copy of the `journals` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. Licence: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_journals UUID '1d34589c-2d5b-5631-8725-7e9959d88417'
(
    id Int32,
    code Nullable(String),
    name Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
