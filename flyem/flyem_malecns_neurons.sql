-- Male CNS: the annotated bodies of the complete central nervous system of a male fruit fly (v1.0.1, December
-- 2026) - cell type, class, side, matches in the other connectomes. Empty strings are unknown.
ATTACH TABLE datasets.flyem_malecns_neurons UUID 'f8dd2952-fe9d-543e-8f28-cde41d95a043'
(
    body UInt64 COMMENT 'Segment id, the key of every flyem_malecns table',
    type LowCardinality(String) COMMENT 'Cell type', instance LowCardinality(String) COMMENT 'Type with side',
    superclass LowCardinality(String), class LowCardinality(String), subclass LowCardinality(String), supertype LowCardinality(String),
    status LowCardinality(String), status_label LowCardinality(String),
    soma_side LowCardinality(String), root_side LowCardinality(String), soma_neuromere LowCardinality(String),
    entry_nerve LowCardinality(String), exit_nerve LowCardinality(String),
    birthtime LowCardinality(String), itolee_hemilineage LowCardinality(String), truman_hemilineage LowCardinality(String),
    dimorphism LowCardinality(String) COMMENT 'Difference from the female brain, if any', fru_dsx LowCardinality(String),
    receptor_type LowCardinality(String), serial_motif LowCardinality(String),
    flywire_type LowCardinality(String) COMMENT 'The matching type in flywire_neurons', hemibrain_type LowCardinality(String), manc_type LowCardinality(String),
    manc_body Nullable(UInt64) COMMENT 'The matching flyem_manc_neurons.body', manc_group Nullable(UInt64), manc_serial Nullable(UInt64),
    group Nullable(UInt64), mcns_serial Nullable(UInt64),
    optic_lobe_hex1 Nullable(Int16), optic_lobe_hex2 Nullable(Int16),
    synonyms String, matching_notes String, vfb_id String COMMENT 'Virtual Fly Brain',
    soma_location Array(Int64) COMMENT 'x, y, z in voxels of 8 nm; empty if unknown', tosoma_location Array(Int64),
    predicted_nt LowCardinality(String) COMMENT 'Neurotransmitter predicted for the body (v1.0)', predicted_nt_confidence Nullable(Float32),
    celltype_predicted_nt LowCardinality(String) COMMENT 'The same over the whole type', consensus_nt LowCardinality(String) COMMENT 'The one to use',
    ground_truth_nt LowCardinality(String) COMMENT 'From experiments'
)
ENGINE = MergeTree
ORDER BY body
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
