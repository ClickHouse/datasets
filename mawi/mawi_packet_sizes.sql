-- The packet size histogram of each trace, where the analysis page carried one. Buckets are
-- powers of two over the whole frame including MAC headers, so the bimodal shape every packet
-- trace has - tiny acknowledgements and full-MTU data - is visible directly.
ATTACH TABLE datasets.mawi_packet_sizes UUID '28c35dcc-035f-5421-9aee-d05a79c9c452'
(
    samplepoint LowCardinality(String),
    trace_id String,
    size_min UInt32,
    size_max UInt32,
    packets UInt64
)
ENGINE = MergeTree
ORDER BY (samplepoint, trace_id, size_min)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
