-- Male CNS: the predicted neurotransmitter of every presynaptic site (v1.0), as seven probabilities.
ATTACH TABLE datasets.flyem_malecns_tbars UUID '5dc19c66-d154-5b74-b07d-0589982055cd'
(
    point_id UInt64, body UInt64 COMMENT 'At v1.0; flyem_malecns_synapse_points has the current one', supervoxel UInt64,
    x UInt32 COMMENT 'Voxels of 8 nm', y UInt32, z UInt32, conf Float32,
    major LowCardinality(String), region LowCardinality(String),
    acetylcholine Float32, dopamine Float32, gaba Float32, glutamate Float32, histamine Float32, octopamine Float32, serotonin Float32,
    split LowCardinality(String) COMMENT 'train or validation if the site was used to fit the model'
)
ENGINE = MergeTree
ORDER BY (body, point_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
