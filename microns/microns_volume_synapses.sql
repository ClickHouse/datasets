-- MICrONS: the synapses of the consortium's three other volumes of mouse visual cortex: the layer 2/3
-- volume of phase 1 (pinky, v185, proofread), basil and the interneuron volume (automatic segmentation).
-- Positions are voxels of the volume; segment ids are unrelated between volumes.
ATTACH TABLE datasets.microns_volume_synapses UUID '9460be47-7c0d-5b35-974a-a393dbc5fa4f'
(
    volume LowCardinality(String) COMMENT 'layer23, basil or interneuron',
    id UInt64,
    pre_segment_id UInt64,
    post_segment_id UInt64,
    size UInt32 COMMENT 'Cleft size in voxels',
    pre_x UInt32, pre_y UInt32, pre_z UInt32,
    x Float32 COMMENT 'Center of the cleft', y Float32, z Float32,
    post_x UInt32, post_y UInt32, post_z UInt32
)
ENGINE = MergeTree
ORDER BY (volume, pre_segment_id, post_segment_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
