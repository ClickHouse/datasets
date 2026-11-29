-- Experimental formation energies OQMD compares against: delta_e (and delta_g where known) in eV/atom, with
-- the source (SSUB, IIT, ...). dft = 1 marks rows that are DFT values kept for reference.
--
-- A faithful copy of the `expt_formation_energies` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. Licence: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_expt_formation_energies UUID 'b86ea951-e99a-589e-a088-33a57120f3f8'
(
    id Int32,
    composition_id Nullable(String),
    delta_e Nullable(Float64),
    delta_g Nullable(Float64),
    source Nullable(String),
    dft Int8
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
