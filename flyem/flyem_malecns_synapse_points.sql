-- Male CNS: every synaptic site, pre- and postsynaptic in rows of their own, with where in the nervous
-- system it is - down to the column and layer in the optic lobes. '<unspecified>' is outside any region.
ATTACH TABLE datasets.flyem_malecns_synapse_points UUID 'ae031ab8-3dc2-59e2-b536-0ac1d9ffe030'
(
    point_id UInt64 COMMENT 'Packed position; joins flyem_malecns_tbars',
    body UInt64, supervoxel UInt64,
    kind LowCardinality(String) COMMENT 'PreSyn or PostSyn',
    x UInt32 COMMENT 'Voxels of 8 nm', y UInt32, z UInt32, conf Float32,
    compartment LowCardinality(String) COMMENT 'axon, dendrite, linker, cell-body-fiber or unknown',
    major LowCardinality(String) COMMENT 'CentralBrain, Optic(L), Optic(R), CV (neck) or VNC',
    superprimary LowCardinality(String), region LowCardinality(String) COMMENT 'Primary neuropil', subprimary LowCardinality(String),
    medulla_column LowCardinality(String) COMMENT 'Either side: the name says which', lobula_column LowCardinality(String), lobula_plate_column LowCardinality(String),
    medulla_layer LowCardinality(String), lobula_layer LowCardinality(String), lobula_plate_layer LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (body, kind, point_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
