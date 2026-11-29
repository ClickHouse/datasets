-- What each Open Catalyst system is: the bulk material, the surface cut, the adsorbate and where it
-- sits, from the mapping files OC20 and OC22 publish alongside the trajectories. One row per system;
-- join to open_catalyst_frames on (project, system_id).
--
--   OC20  oc20_data_mapping.pkl   1,281,041 adsorbate+slab systems (train, val and test of every task)
--         mapping_adslab_slab.pkl   the clean-slab system of each one        -> slab_system_id
--         oc22/oc20_ref.pkl         the reference energy that turns an OC20 total energy into an
--                                   adsorption energy                          -> reference_energy
--   OC22  oc22_metadata.pkl         62,331 systems, slabs and adsorbate+slabs
--
-- The files are Python pickles. They are read with an unpickler that refuses every class but
-- numpy's scalar and dtype, so nothing in them can run code.
--
--     -- How often each OC20 adsorbate ends up not where it was put.
--     SELECT ads_symbols, count(), round(100 * countIf(anomaly != 0) / count(), 1) AS pct_anomalous
--     FROM datasets.open_catalyst_systems WHERE project = 'OC20' GROUP BY ads_symbols ORDER BY 3 DESC
ATTACH TABLE datasets.open_catalyst_systems UUID 'f334a9dd-54a2-5980-a6ad-5bdffa1819aa'
(
    project LowCardinality(String) COMMENT 'OC20 or OC22',
    system_id String COMMENT 'As in open_catalyst_frames: OC20 random<n>; OC22 the traj_id (or the sid where a system has no trajectory)',
    sid Nullable(UInt32) COMMENT 'OC22: the integer system id the LMDBs use; NULL for OC20',
    split LowCardinality(String) COMMENT 'OC20: the split the mapping assigns (train, val_id, ..., test_is, ...); empty for OC22, whose mapping does not say',
    bulk_id String COMMENT 'OC20: internal bulk index (one of ~11,500); OC22: the Materials Project id',
    bulk_mpid String COMMENT 'Materials Project id of the bulk (OC20 bulk_mpid; OC22 bulk_id again)',
    bulk_symbols String COMMENT 'Composition of the bulk cell, e.g. Si2Ti2Y2',
    ads_id Nullable(UInt16) COMMENT 'OC20: which of the 82 adsorbates; NULL for OC22',
    ads_symbols String COMMENT 'The adsorbate, e.g. *N2 (OC20) or HO2 (OC22); empty for a bare slab',
    nads Nullable(UInt8) COMMENT 'OC22: how many adsorbates; 0 for a bare slab',
    miller_index Array(Int8) COMMENT 'Miller indices of the surface',
    shift Nullable(Float64) COMMENT 'OC20: c-direction shift that chose the termination (pymatgen convention)',
    top Nullable(Bool) COMMENT 'OC20: whether the top or the bottom of the enumerated surface was used',
    adsorption_site Array(Array(Float64)) COMMENT 'OC20: Cartesian coordinates of each binding adsorbate atom',
    material_class Nullable(UInt8) COMMENT 'OC20: 0 intermetallic, 1 metalloid, 2 non-metal, 3 halide',
    anomaly Nullable(UInt8) COMMENT 'OC20 heuristic flag: 0 none, 1 adsorbate dissociated, 2 desorbed, 3 surface reconstructed, 4 misplaced CHCOH',
    slab_system_id String COMMENT 'The system id of the bare slab (OC20 random<n>, OC22 its traj_id or sid); empty if none',
    reference_energy Nullable(Float64) COMMENT 'OC20: slab plus gas-phase reference, eV; total energy minus this is the adsorption energy'
)
ENGINE = MergeTree
ORDER BY (project, system_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
