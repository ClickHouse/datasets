-- openFDA cosmetic/event: one row per adverse event report about a cosmetic.
ATTACH TABLE datasets.openfda_cosmetic_events UUID 'e220de73-c574-570f-a8c0-d6eb92146d84'
(
    report_number String COMMENT 'The report number',
    meddra_version Nullable(UInt32) COMMENT 'The MedDRA version',
    outcomes Array(LowCardinality(String)),
    patient Tuple(
        gender LowCardinality(String),
        age LowCardinality(String),
        age_unit LowCardinality(String)),
    event_date String COMMENT 'Date of the adverse event (when it was considered to have started)',
    latest_received_date Nullable(Date32) COMMENT 'Date the latest report was received by FDA',
    reactions Array(LowCardinality(String)),
    report_type LowCardinality(String) COMMENT 'The type of the report',
    initial_received_date Nullable(Date32) COMMENT 'Date the report was received by FDA',
    report_version Nullable(UInt32) COMMENT 'The report version',
    products Array(Tuple(
        role LowCardinality(String),
        product_name String)),
    legacy_report_id String COMMENT 'The legacy report number'
)
ENGINE = MergeTree
ORDER BY report_number
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
