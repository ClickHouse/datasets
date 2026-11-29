-- Every atom of every structure: element, fractional coordinates x, y, z in the lattice of its structure,
-- the force on it (fx, fy, fz, eV/angstrom), magnetic moment, charge and occupancy. The dump starts at id
-- 493474: atoms of structures that were deleted are gone.
--
-- A faithful copy of the `atoms` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. Licence: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_atoms UUID 'a58cec67-2eba-52e0-af85-732bd64e4861'
(
    id Int32,
    structure_id Int32,
    site_id Nullable(Int32),
    element_id LowCardinality(String),
    ox Nullable(Int32),
    x Float64,
    y Float64,
    z Float64,
    fx Nullable(Float64),
    fy Nullable(Float64),
    fz Nullable(Float64),
    magmom Nullable(Float64),
    charge Nullable(Float64),
    volume Nullable(Float64),
    occupancy Float64,
    wyckoff_id Nullable(Int32)
)
ENGINE = MergeTree
ORDER BY (structure_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
