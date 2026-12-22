-- Male CNS: every segment with a synapse, 88 million of them - mostly fragments; the annotated ones are in
-- flyem_malecns_neurons.
ATTACH TABLE datasets.flyem_malecns_bodies UUID '1dc703e6-ebb8-537c-ad12-8b699fe6bbd7'
(
    body UInt64,
    rank UInt32 COMMENT 'By number of synapses',
    pre UInt32 COMMENT 'Presynaptic sites', post UInt32 COMMENT 'Postsynaptic sites', downstream UInt32 COMMENT 'Synapses made onto others',
    synweight UInt32 COMMENT 'downstream + post',
    axon_in UInt32, dendrite_in UInt32, axon_out UInt32, dendrite_out UInt32,
    status LowCardinality(String), superclass LowCardinality(String), class LowCardinality(String), type LowCardinality(String), instance LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY body
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
