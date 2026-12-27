-- openFDA device/event: the patients of each MAUDE report.
ATTACH TABLE datasets.openfda_device_event_patients UUID 'a88112bc-c9ca-58a3-b099-eed0680f7407'
(
    mdr_report_key UInt32,
    patient_sequence_number LowCardinality(String),
    date_received Nullable(Date32) COMMENT 'Date the report about this patient was received',
    sequence_number_treatment Array(String),
    sequence_number_outcome Array(LowCardinality(String)),
    patient_age LowCardinality(String) COMMENT 'Patient''s age',
    patient_sex LowCardinality(String) COMMENT 'Patient''s gender',
    patient_weight LowCardinality(String) COMMENT 'Patient''s weight',
    patient_ethnicity LowCardinality(String) COMMENT 'Patient''s ethnicity',
    patient_race LowCardinality(String) COMMENT 'Patient''s race',
    patient_problems Array(LowCardinality(String))
)
ENGINE = MergeTree
ORDER BY mdr_report_key
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
