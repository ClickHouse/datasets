-- Every DFT frame the Open Catalyst Project has published with its labels: OC20 (adsorbates on
-- catalyst surfaces), OC22 (oxide surfaces) and ODAC23 (CO2 and H2O in metal-organic frameworks).
-- One row per structure for which VASP computed an energy and the force on every atom - each
-- step of each relaxation, each MD snapshot, each rattled structure.
--
-- `source` is the release archive a row came from, and it matters, because the archives overlap
-- by design:
--
--   OC20  s2ef_train_all, s2ef_val_id, s2ef_val_ood_ads, s2ef_val_ood_cat, s2ef_val_ood_both
--             the S2EF task: frames sampled from adsorbate+slab relaxations, 134 M + 4 M
--         s2ef_rattled, s2ef_md
--             S2EF extras: rattled structures and short ab-initio MD from relaxed states
--         is2res_train_trajectories, is2res_val_{id,ood_ads,ood_cat,ood_both}_trajectories
--             every frame of the IS2RE/IS2RS relaxations, in order
--         slab_trajectories
--             relaxations of the bare catalyst surfaces
--   OC22  oc22_trajectories   every frame of the S2EF-Total and IS2RE-Total relaxations
--   ODAC23 odac23_extxyz_train, odac23_extxyz_val   every frame of the MOF+adsorbate relaxations
--
-- An S2EF frame of OC20 is usually also a frame of an IS2RE trajectory (same system_id, same frame
-- number); the S2EF sets also cover systems whose trajectories were not released, and the
-- trajectories hold frames the S2EF sample skipped. Count within one source, or deduplicate on
-- (system_id, frame) across them.
--
--     -- Adsorption energy along one OC20 relaxation.
--     SELECT frame, energy - reference_energy AS adsorption_ev
--     FROM datasets.open_catalyst_frames
--     WHERE source = 's2ef_val_id' AND system_id = 'random2163697' ORDER BY frame
--
-- Units: eV, eV/angstrom, angstrom. Not loaded: the test splits (OC20 withholds their labels; the
-- OC22 and ODAC23 ones exist only as LMDBs of pickled PyTorch Geometric objects), and the S2EF
-- 200K/2M/20M subsets and per-adsorbate trajectory tarballs, which repeat rows already here.
ATTACH TABLE datasets.open_catalyst_frames UUID 'd9686918-e88f-5299-87f5-91859b1cd290'
(
    project LowCardinality(String) COMMENT 'OC20, OC22 or ODAC23',
    source LowCardinality(String) COMMENT 'The release archive, e.g. s2ef_train_all, is2res_val_id_trajectories, oc22_trajectories, odac23_extxyz_train',
    split LowCardinality(String) COMMENT 'train, val_id, val_ood_ads, val_ood_cat, val_ood_both or val as the archive is labelled; empty for slab_trajectories and oc22_trajectories, which mix them',
    system_id String COMMENT 'OC20: random<n>, the adsorbate+catalyst (or slab) system; OC22: the traj_id from the file name; ODAC23: the sid',
    frame UInt32 COMMENT 'Position along the system''s relaxation: OC20 S2EF from the .txt (frame<k>), trajectories and OC22 by order in the file, ODAC23 the fid',
    -- Where the row came from, which is also how the loader knows what it has already loaded.
    member String COMMENT 'The file inside the archive (for S2EF, the .extxyz.xz of the pair)',
    member_index UInt32 COMMENT 'The frame''s position in that file, from 0',
    archive_offset UInt64 COMMENT 'Byte offset of the member''s tar header in the (uncompressed) archive',
    natoms UInt16,
    symbols Array(LowCardinality(String)) COMMENT 'Element of each atom, in the order of positions and forces',
    elements Array(LowCardinality(String)) COMMENT 'Distinct elements, sorted',
    formula String COMMENT 'Unreduced formula, elements in alphabetical order, e.g. C1H2O1Pt36',
    positions Array(Array(Float64)) COMMENT 'Cartesian position of each atom, [x, y, z], angstrom',
    forces Array(Array(Float64)) COMMENT 'Force on each atom, [fx, fy, fz], eV/angstrom',
    move_mask Array(Bool) COMMENT 'OC20 only: false for atoms held fixed in the relaxation (the subsurface layers); empty elsewhere',
    tags Array(UInt8) COMMENT 'OC20: 0 subsurface, 1 surface, 2 adsorbate; ODAC23: 0 framework, 1 CO2, 2 H2O (as observed in the files); empty for OC22',
    cell Array(Array(Float64)) COMMENT 'Lattice vectors, three rows of three, angstrom',
    pbc Array(Bool),
    energy Float64 COMMENT 'The energy as the file gives it, eV: the DFT total for OC20 and OC22; for ODAC23 already referenced (adsorption energy)',
    total_energy Nullable(Float64) COMMENT 'The DFT total energy, eV: equal to energy for OC20 and OC22, raw_y for ODAC23',
    free_energy Nullable(Float64) COMMENT 'VASP free energy (with the smearing term), eV, where published',
    reference_energy Nullable(Float64) COMMENT 'OC20 S2EF: energy of the clean slab plus gas-phase references; energy - reference_energy is the adsorption energy. NULL elsewhere (for OC20 trajectories see open_catalyst_systems)',
    info Map(LowCardinality(String), String) COMMENT 'Every other per-frame key of the source: ODAC23 name, nco2, nh2o, oms, defective, ...; OC22 calculator_name, dipole, and calculator_parameters (the VASP settings, on the first frame and wherever they change)'
)
ENGINE = MergeTree
-- Source first: each archive is loaded and resumed on its own, and a query almost always means
-- one of them. Then a system's frames together, in order.
ORDER BY (project, source, system_id, frame, member_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
