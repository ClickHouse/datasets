-- MICrONS: one row per skeletonized neuron of minnie65 (v661), with the lengths of its compartments.
-- The nodes are in microns_skeleton_nodes.
ATTACH TABLE datasets.microns_skeletons UUID 'f5af4d13-83ee-5e35-a05f-09e0e077212e'
(
    root_id UInt64 COMMENT 'Segment at v661',
    nucleus_id UInt32,
    supervoxel_id UInt64,
    soma_x Float32 COMMENT 'Nanometers', soma_y Float32, soma_z Float32,
    path_length Float32 COMMENT 'Nanometers, all compartments',
    axon_length Float32, basal_length Float32, apical_length Float32,
    status_axon LowCardinality(String) COMMENT 'Proofreading of the axon: non, clean or extended',
    status_dendrite LowCardinality(String),
    pipeline LowCardinality(String) COMMENT 'tracing_pipeline: what was done to an axon that was not proofread',
    doc String CODEC(ZSTD(3)) COMMENT 'The full metadata record, JSON'
)
ENGINE = MergeTree
ORDER BY (nucleus_id, root_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
