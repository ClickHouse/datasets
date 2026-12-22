-- H01: the cell bodies, with their type and cortical layer.
ATTACH TABLE datasets.h01_somas UUID '87dcc1a8-e993-505c-8399-b5546253bae7'
(
    soma_id UInt32,
    cell_type LowCardinality(String) COMMENT 'PYRAMIDAL, INTERNEURON, ASTROCYTE, OLIGO, ...',
    layer LowCardinality(String) COMMENT 'Layer 1 to Layer 6, White matter',
    c3_segment_id UInt64 COMMENT 'c3 segment of the cell, for h01_synapses and h01_segments; 0 if none',
    c3_segment_id_manual UInt64 COMMENT 'The same, chosen by hand',
    c2_segment_id UInt64, c2_segment_id_manual UInt64,
    base_segment_id UInt64,
    proofread_segment_id UInt64 COMMENT 'Among the 104 proofread cells; 0 if not one of them',
    x UInt32, y UInt32, z UInt32 COMMENT 'Voxels of 4 x 4 x 33 nm, as in h01_synapses'
)
ENGINE = MergeTree
ORDER BY soma_id
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
