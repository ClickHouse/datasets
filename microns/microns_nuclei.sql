-- MICrONS: every nucleus detected in minnie65, with the published cell type predictions. The nucleus id
-- is the stable name of a cell: root ids change with proofreading, nucleus ids do not.
ATTACH TABLE datasets.microns_nuclei UUID '0c11de09-2eb2-582e-a5f6-85daf5e9339e'
(
    nucleus_id UInt32,
    x UInt32 COMMENT 'Voxels of 4 nm', y UInt32 COMMENT 'Voxels of 4 nm; grows with cortical depth', z UInt32 COMMENT 'Voxels of 40 nm',
    volume Float32 COMMENT 'Cubic micrometers',
    supervoxel_id UInt64 COMMENT '0 if the nucleus is outside the segmentation',
    root_id_v117 UInt64 COMMENT 'Segment at v117 (June 2021). Join microns_connections by nucleus id instead',
    is_neuron Nullable(Bool) COMMENT 'Classifier on the shape of the nucleus (nucleus_neuron_svm)',
    soma_class LowCardinality(String) COMMENT 'excitatory or inhibitory, from the soma (allen_soma_ei_class_model_v1)',
    column_type LowCardinality(String) COMMENT 'Manual type of the cells in the V1 column (allen_visp_column_soma_coarse_types_v1)',
    column_class LowCardinality(String) COMMENT 'aibs_coarse_excitatory, _inhibitory or _nonneuronal, for the same cells'
)
ENGINE = MergeTree
ORDER BY nucleus_id
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
