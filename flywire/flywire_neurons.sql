-- FlyWire: the neurons of the brain and what is known of each - class, cell type, hemilineage,
-- neurotransmitter, side. The community annotations, version 3.2.0. Empty strings are unknown.
ATTACH TABLE datasets.flywire_neurons UUID '8712560e-7d74-5e69-98f3-eae23630b86c'
(
    root_id UInt64,
    supervoxel_id UInt64,
    is_neuron Bool COMMENT 'false for the glia and other cells of the second annotation file',
    proofread Bool COMMENT 'In the list of proofread neurons of materialization 783',
    flow LowCardinality(String) COMMENT 'intrinsic, afferent or efferent',
    super_class LowCardinality(String), cell_class LowCardinality(String), cell_sub_class LowCardinality(String),
    supertype LowCardinality(String), cell_type LowCardinality(String), hemibrain_type LowCardinality(String),
    ito_lee_hemilineage LowCardinality(String), hartenstein_hemilineage LowCardinality(String),
    top_nt LowCardinality(String) COMMENT 'Predicted neurotransmitter', top_nt_conf Nullable(Float32),
    known_nt LowCardinality(String) COMMENT 'From the literature', known_nt_source String,
    side LowCardinality(String), nerve LowCardinality(String),
    vfb_id String COMMENT 'Virtual Fly Brain', fbbt_id String COMMENT 'FlyBase anatomy ontology',
    status LowCardinality(String), dimorphism LowCardinality(String), matching_notes String,
    fru_dsx LowCardinality(String), synonyms String,
    x Float64 COMMENT 'A point on the cell, voxels of 4 x 4 x 40 nm', y Float64, z Float64,
    soma_x Nullable(Float64), soma_y Nullable(Float64), soma_z Nullable(Float64),
    nucleus_id Nullable(UInt64)
)
ENGINE = MergeTree
ORDER BY root_id
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
