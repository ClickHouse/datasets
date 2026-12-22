-- Hemibrain: the traced neurons of the central brain of a female fruit fly (v1.2).
ATTACH TABLE datasets.flyem_hemibrain_neurons UUID 'f6645553-fa0c-555c-8342-96cbe437b290'
(
    body UInt64, type LowCardinality(String) COMMENT 'Cell type', instance String
)
ENGINE = MergeTree
ORDER BY body
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
