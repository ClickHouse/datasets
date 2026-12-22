-- MICrONS: which recorded unit is which reconstructed cell - the manual matches of the first public
-- release. Join microns_units by (session, scan_idx, unit_id) and microns_synapses by supervoxel.
ATTACH TABLE datasets.microns_coregistration UUID 'a2c93cb4-414a-5660-ba5a-22c29e1ffeab'
(
    id UInt32,
    session UInt8, scan_idx UInt8, unit_id UInt32,
    x UInt32, y UInt32, z UInt32 COMMENT 'Voxels of 4 x 4 x 40 nm',
    supervoxel_id UInt64,
    root_id_v117 UInt64 COMMENT 'Segment at v117'
)
ENGINE = MergeTree
ORDER BY (session, scan_idx, unit_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
