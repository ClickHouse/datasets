-- Every composition OQMD knows, keyed by its formula as qmpy writes it (element counts in alphabetical order,
-- e.g. 'Fe2 O3'); generic is the anonymous formula (A2B3).
--
-- A faithful copy of the `compositions` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. License: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_compositions UUID 'e5ad2cbb-c8d6-5238-8b83-64dd83b7d93c'
(
    formula String,
    generic Nullable(String),
    ntypes Nullable(Int32),
    mass Nullable(Float64),
    meidema Nullable(Float64),
    structure_id Nullable(Int32),
    element_list Nullable(String)
)
ENGINE = MergeTree
ORDER BY formula
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
