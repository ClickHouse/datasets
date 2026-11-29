-- Every crystal structure OQMD holds: the ICSD inputs, and the input and output cell of every calculation.
-- The lattice vectors are the rows (x1, x2, x3), (y1, y2, y3), (z1, z2, z3), angstrom; sxx..szx the stress,
-- kbar. Atoms are in oqmd_atoms by structure_id. coords is empty in the dump.
--
-- A faithful copy of the `structures` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. Licence: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_structures UUID 'af316e3e-8397-5033-a20a-4bcc7f9dff9d'
(
    id Int32,
    entry_id Nullable(Int32),
    reference_id Nullable(Int32),
    label Nullable(String),
    prototype_id Nullable(String),
    measured Int8,
    composition_id Nullable(String),
    natoms Nullable(Int32),
    nsites Nullable(Int32),
    ntypes Nullable(Int32),
    x1 Float64,
    x2 Float64,
    x3 Float64,
    y1 Float64,
    y2 Float64,
    y3 Float64,
    z1 Float64,
    z2 Float64,
    z3 Float64,
    sxx Float64,
    syy Float64,
    szz Float64,
    sxy Float64,
    syz Float64,
    szx Float64,
    spacegroup_id Nullable(Int32),
    energy Nullable(Float64),
    energy_pa Nullable(Float64),
    magmom Nullable(Float64),
    magmom_pa Nullable(Float64),
    delta_e Nullable(Float64),
    meta_stability Nullable(Float64),
    fit_id Nullable(String),
    volume Nullable(Float32),
    volume_pa Nullable(Float32),
    coords Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
