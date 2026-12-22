-- MANC: the neurons of the ventral nerve cord of a male fruit fly (v1.2.3).
ATTACH TABLE datasets.flyem_manc_neurons UUID '462c1d2d-3e64-539e-8a7e-0f8a35d984e6'
(
    body UInt64,
    type LowCardinality(String) COMMENT 'Cell type',
    pre UInt32 COMMENT 'Presynaptic sites', post UInt32 COMMENT 'Postsynaptic sites',
    tags Array(LowCardinality(String)) COMMENT 'key:value annotations: class, hemilineage, side, predicted transmitter and more'
)
ENGINE = MergeTree
ORDER BY body
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
