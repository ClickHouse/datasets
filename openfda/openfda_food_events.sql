-- openFDA food/event: CAERS, one row per adverse event report about a food or a dietary supplement.
ATTACH TABLE datasets.openfda_food_events UUID '8304ce99-a0d1-5a46-89e4-eb7b5b5a2ae1'
(
    report_number String COMMENT 'The report number',
    outcomes Array(LowCardinality(String)),
    date_created Nullable(Date32) COMMENT 'Date the report was received by FDA',
    reactions Array(LowCardinality(String)),
    date_started Nullable(Date32) COMMENT 'Date of the adverse event (when it was considered to have started)',
    consumer Tuple(
        age LowCardinality(String),
        age_unit LowCardinality(String),
        gender LowCardinality(String)),
    products Array(Tuple(
        role LowCardinality(String),
        name_brand String,
        industry_code LowCardinality(String),
        industry_name LowCardinality(String)))
)
ENGINE = MergeTree
ORDER BY report_number
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
