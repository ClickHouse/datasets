-- FlyWire: the skeletons of the proofread neurons (783), healed and downsampled: a tree of points per neuron.
ATTACH TABLE datasets.flywire_skeleton_nodes UUID '755555a4-4bc8-5610-8df1-d3b7b5e8538a'
(
    root_id UInt64,
    node UInt32,
    parent Int32 COMMENT '-1 at the root',
    x Float32 COMMENT 'Nanometers', y Float32, z Float32,
    radius Int32
)
ENGINE = MergeTree
ORDER BY (root_id, node)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
