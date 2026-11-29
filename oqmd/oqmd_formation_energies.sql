-- Formation energies and hull distances. fit_id = 'standard' is the one OQMD reports (one per entry, a few
-- entries have two); 'nothing' and 'everything' are the alternative elemental-reference fits. delta_e is the
-- formation energy and stability the distance from the convex hull, both eV/atom; stability < 0 means on the
-- hull, by that much below the competing phases.
--
-- A faithful copy of the `formation_energies` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. Licence: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_formation_energies UUID '56c5ac79-5393-57cd-978a-01a81e286cef'
(
    id Int32,
    composition_id Nullable(String),
    entry_id Nullable(Int32),
    calculation_id Nullable(Int32),
    description Nullable(String),
    fit_id Nullable(String),
    stability Nullable(Float64),
    delta_e Nullable(Float64)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
