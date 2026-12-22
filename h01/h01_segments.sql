-- H01: what each c3 segment is made of: counts of base supervoxels by predicted compartment, and of
-- synapses in and out by type.
ATTACH TABLE datasets.h01_segments UUID 'c56e0c4a-7403-52e9-bcf8-e53f52af5402'
(
    segment_id UInt64,
    axon UInt32, dendrite UInt32, astrocyte UInt32, soma UInt32, cilium UInt32, ais UInt32 COMMENT 'Axon initial segment',
    myelinated_axon UInt32, myelin_internal UInt32, spine UInt32,
    incoming_excitatory UInt32, incoming_inhibitory UInt32,
    outgoing_excitatory UInt32, outgoing_inhibitory UInt32
)
ENGINE = MergeTree
ORDER BY segment_id
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
