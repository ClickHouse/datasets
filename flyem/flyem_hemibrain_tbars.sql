-- Hemibrain: the predicted neurotransmitter of every presynaptic site (v1.2), as seven probabilities.
ATTACH TABLE datasets.flyem_hemibrain_tbars UUID '4ab157cd-b409-5430-ac24-f40d1a6a6eb2'
(
    body UInt64, supervoxel UInt64, region LowCardinality(String),
    x UInt32 COMMENT 'Voxels of 8 nm', y UInt32, z UInt32, conf Float32,
    gaba Float32, acetylcholine Float32, glutamate Float32, serotonin Float32, octopamine Float32, dopamine Float32, neither Float32
)
ENGINE = MergeTree
ORDER BY (body, x, y, z)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
