-- Hemibrain: the mitochondria, with size, shape and the neuron each is in.
ATTACH TABLE datasets.flyem_hemibrain_mitochondria UUID '5c27b8fc-baff-5e16-9288-0840b2da6fca'
(
    mito_id UInt64, body UInt64, type LowCardinality(String) COMMENT 'Cell type of the body', region LowCardinality(String),
    x UInt32 COMMENT 'Voxels of 8 nm', y UInt32, z UInt32,
    size UInt64 COMMENT 'Voxels', majority_class UInt8 COMMENT 'Texture class 1 to 3', class_1 UInt64, class_2 UInt64, class_3 UInt64,
    r0 Float32 COMMENT 'Semi-axes of the fitted ellipsoid', r1 Float32, r2 Float32, eccentricity Float32
)
ENGINE = MergeTree
ORDER BY (body, mito_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
