-- The 230 space groups, with Hermann-Mauguin, Hall, Pearson and Schoenflies symbols.
--
-- A faithful copy of the `spacegroups` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. License: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_spacegroups UUID '40e4f329-32f7-5a6c-ae74-9a99fe9571fb'
(
    number Int32,
    hm Nullable(String),
    hall Nullable(String),
    pearson String,
    schoenflies String,
    lattice_system String,
    centrosymmetric Int8
)
ENGINE = MergeTree
ORDER BY number
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
