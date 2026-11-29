-- Meta's Open Materials 2024 (OMat24): about 110 million DFT single-point calculations on inorganic
-- bulk crystals - the structure, the total energy, the force on every atom and the stress on the
-- cell - plus sAlex, the 11 million Alexandria structures Meta published alongside it. One row per
-- calculation, every row of every published train and validation file.
--
-- The structures are deliberately not equilibrium ones. Most are rattled (atoms displaced at
-- random, Boltzmann-weighted at 300, 500 or 1000 K) or snapshots of ab-initio molecular dynamics at
-- 1000 K and 3000 K, because the dataset exists to train machine-learned interatomic potentials,
-- and a potential has to know what happens away from the minimum. `subset` says which generator
-- produced a row; `task_type` says whether it is a static calculation, an MD frame or a
-- relaxation step.
--
-- Units are the source's: energy in eV, forces in eV/angstrom, stress in eV/angstrom^3 (Voigt
-- order xx, yy, zz, yz, xz, xy; ASE's convention, where negative is compressive), lengths in
-- angstrom. DFT: VASP, PBE or PBE+U with Materials Project compatible settings.
--
--     -- Energy per atom against the Materials Project 2020 corrected energy, by generator.
--     SELECT subset, count(), avg(energy / natoms), avg(energy_corrected_mp2020 / natoms)
--     FROM datasets.omat24 WHERE split = 'train' GROUP BY subset ORDER BY subset
--
-- Not loaded: the "1M" subsplit (a random sample of these same rows, a convenience for model
-- development), and the old validation files of 2024-10-18 (replaced on 2024-12-20 because they
-- contained duplicated structures; only the corrected ones are here).
ATTACH TABLE datasets.omat24 UUID 'b65cf81c-8cbc-5bb2-beb5-e29700e98e7b'
(
    split LowCardinality(String) COMMENT 'train or val, as published',
    subset LowCardinality(String) COMMENT 'The input generator: rattled-1000, rattled-500-subsampled, aimd-from-PBE-3000-nvt, rattled-relax, ..., or sAlex for the Alexandria subsample',
    -- Where the row came from: the .aselmdb file inside the release tarball and its key in it.
    -- Together they are the row's identity in the source, and the loader uses them to resume.
    source_file String COMMENT 'The ASE LMDB file in the tarball, e.g. rattled-relax/db_242.aselmdb',
    source_row UInt32 COMMENT 'The row key in that LMDB file (ASE DB ids start at 1)',
    sid String COMMENT 'Structure id. For OMat24, <parent>_<n>_<subset>_<random>[_<frame>]; for AIMD and rattled-relax rows the trailing number is the step along the trajectory',
    parent_id String COMMENT 'The Alexandria structure the calculation started from (agm...); empty for sAlex',
    frame Nullable(UInt32) COMMENT 'Trajectory step, parsed from the end of sid for aimd-* and rattled-relax rows; NULL for single rattled structures and for sAlex',
    unique_id String COMMENT 'ASE DB unique id, 32 hex characters',
    task_type LowCardinality(String) COMMENT 'Static, Molecular Dynamics or Structure Optimization; empty for sAlex, which does not say',
    calc_id LowCardinality(String) COMMENT 'Calculation family as the source labels it (equals subset for OMat24); empty for sAlex',
    natoms UInt16,
    numbers Array(UInt8) COMMENT 'Atomic number of each atom, in the order of positions and forces',
    elements Array(LowCardinality(String)) COMMENT 'Distinct element symbols, sorted, derived from numbers',
    formula String COMMENT 'Unreduced formula derived from numbers, elements in alphabetical order, e.g. Ru6Th6Zr6',
    composition_reduced String COMMENT 'Reduced composition as the source writes it, e.g. Th1 Zr1 Ru1; empty for sAlex',
    prototype_label String COMMENT 'AFLOW prototype label of this structure, e.g. ABC_aP18_1_6a_6a_6a:Ru-Th-Zr',
    parent_prototype_label String COMMENT 'AFLOW prototype label of the parent structure; empty for sAlex',
    prototype_error String COMMENT 'Why no prototype label could be assigned, if one could not',
    cell Array(Array(Float64)) COMMENT 'Lattice vectors, three rows of three, angstrom',
    pbc Array(Bool) COMMENT 'Periodic boundary conditions along each lattice vector; always true for bulk crystals',
    positions Array(Array(Float64)) COMMENT 'Cartesian position of each atom, [x, y, z] in angstrom',
    energy Float64 COMMENT 'DFT total energy, eV, uncorrected',
    forces Array(Array(Float64)) COMMENT 'Force on each atom, [fx, fy, fz] in eV/angstrom',
    stress Array(Float64) COMMENT 'Cell stress, Voigt order xx yy zz yz xz xy, eV/angstrom^3',
    initial_magmoms Array(Float64) COMMENT 'Initial magnetic moment per atom fed to VASP, Bohr magneton; empty where the row does not carry them',
    energy_corrected_mp2020 Nullable(Float64) COMMENT 'Total energy with the Materials Project 2020 compatibility corrections applied, eV; NULL where none could be computed',
    energy_correction_uncertainty_mp2020 Nullable(Float64) COMMENT 'Uncertainty of that correction, eV',
    energy_adjustments_mp2020 Array(String) COMMENT 'The individual MP2020 adjustments, as text',
    correction_warnings Array(String) COMMENT 'Warnings pymatgen raised while computing the correction'
)
ENGINE = MergeTree
-- By split and generator first, so that "everything of one subset" and the loader's
-- what-is-already-here query read only their own range; then by parent structure, which puts the
-- frames of one AIMD run or relaxation next to each other.
ORDER BY (split, subset, parent_id, sid)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
