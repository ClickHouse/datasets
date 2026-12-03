-- The elemental reference energies of each fit (eV/atom) that formation energies are measured from.
--
-- A faithful copy of the `reference_energies` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. License: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_reference_energies UUID '6f881d76-f015-5e37-8cef-51eb505251a9'
(
    id Int32,
    element_id String,
    value Float64,
    fit_id Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
