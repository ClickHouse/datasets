-- One row per OQMD entry: a crystal structure the database has calculated, from the ICSD or a prototype decoration.
-- duplicate_of_id points at the entry this one is a duplicate of (itself for unique entries). The current
-- formation energy and stability live in oqmd_formation_energies (fit_id = 'standard'), not in the empty
-- delta_e/stability columns here.
--
-- A faithful copy of the `entries` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. Licence: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_entries UUID '5fae4ca3-1df5-5957-96bf-ea828bfb7043'
(
    id Int32,
    path String,
    label Nullable(String),
    duplicate_of_id Nullable(Int32),
    delta_e Nullable(Float64),
    stability Nullable(Float64),
    composition_id Nullable(String),
    reference_id Nullable(Int32),
    prototype_id Nullable(String),
    ntypes Nullable(Int32),
    natoms Nullable(Int32)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
