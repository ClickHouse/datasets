-- Every VASP calculation behind OQMD: relaxations, the static run, the standard-settings run. label names
-- the step; input_id/output_id are oqmd_structures ids; settings is the INCAR as a Python dict literal.
-- energy is eV per cell, energy_pa eV per atom, band_gap eV, magmom Bohr magnetons.
--
-- A faithful copy of the `calculations` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. Licence: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_calculations UUID '1be23fc5-5cf5-5b60-8884-5a8e1cd483e8'
(
    id Int32,
    configuration Nullable(String),
    label String,
    entry_id Nullable(Int32),
    path Nullable(String),
    composition_id Nullable(String),
    natoms Nullable(Int32),
    input_id Nullable(Int32),
    settings Nullable(String),
    output_id Nullable(Int32),
    energy Nullable(Float64),
    energy_pa Nullable(Float64),
    magmom Nullable(Float64),
    magmom_pa Nullable(Float64),
    dos_id Nullable(Int32),
    band_gap Nullable(Float64),
    irreducible_kpoints Nullable(Float64),
    attempt Nullable(Int32),
    nsteps Nullable(Int32),
    converged Nullable(Int8),
    runtime Nullable(Float64)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
