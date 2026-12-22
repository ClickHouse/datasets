-- MICrONS: every synapse detected in a cubic millimeter of mouse visual cortex (minnie65).
--
-- CAVE materialization v1300 (January 2025), the newest one published as a file: synapses_pni_2 with
-- each side assigned to the cell that owned it at that version. Two sort orders, because a neuron has
-- inputs and outputs: the table is sorted by the presynaptic cell and the projection by the postsynaptic.
--
-- Positions are voxels of 4 x 4 x 40 nm: multiply x and y by 4 and z by 40 for nanometers.
ATTACH TABLE datasets.microns_synapses UUID 'b6914340-719e-589f-9780-7f829a989759'
(
    id UInt64 COMMENT 'Synapse id, stable across materializations',
    pre_root_id UInt64 COMMENT 'Segment (cell) of the presynaptic side at v1300; 0 if none',
    post_root_id UInt64 COMMENT 'Segment (cell) of the postsynaptic side at v1300; 0 if none',
    pre_supervoxel_id UInt64,
    post_supervoxel_id UInt64,
    size UInt32 COMMENT 'Cleft size in voxels, a proxy of synaptic strength',
    pre_x UInt32, pre_y UInt32, pre_z UInt32,
    x UInt32 COMMENT 'Center of the cleft', y UInt32, z UInt32,
    post_x UInt32, post_y UInt32, post_z UInt32,
    PROJECTION by_post (SELECT * ORDER BY post_root_id, pre_root_id, id)
)
ENGINE = MergeTree
ORDER BY (pre_root_id, post_root_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
