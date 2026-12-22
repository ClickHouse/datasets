-- FlyWire: the synapses of a whole adult female fruit fly brain (FAFB, materialization 783), with the
-- predicted neurotransmitter of each. Positions are nanometers.
ATTACH TABLE datasets.flywire_synapses UUID 'f8b9e488-9bdb-594e-9f69-0b64d142255e'
(
    id UInt64,
    pre_root_id UInt64 COMMENT 'Presynaptic neuron, flywire_neurons.root_id',
    post_root_id UInt64 COMMENT 'Postsynaptic neuron, flywire_neurons.root_id',
    neuropil LowCardinality(String) COMMENT 'Brain region; _L and _R are the hemispheres',
    connection_score Float32 COMMENT 'Buhmann et al.; higher is better',
    cleft_score UInt8 COMMENT 'Heinrich et al.; only synapses of 50 and above are published',
    gaba Float32 COMMENT 'Probability of the neurotransmitter, as the five below',
    ach Float32 COMMENT 'Acetylcholine', glut Float32 COMMENT 'Glutamate', oct Float32 COMMENT 'Octopamine',
    ser Float32 COMMENT 'Serotonin', da Float32 COMMENT 'Dopamine',
    pre_x UInt32, pre_y UInt32, pre_z UInt32,
    post_x UInt32, post_y UInt32, post_z UInt32,
    PROJECTION by_post (SELECT * ORDER BY post_root_id, pre_root_id, id)
)
ENGINE = MergeTree
ORDER BY (pre_root_id, post_root_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
