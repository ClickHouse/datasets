-- openFDA device/event: the narratives of each MAUDE report.
ATTACH TABLE datasets.openfda_device_event_texts UUID '0c6f3d8f-187c-5517-bf1f-7dc0913dc2b9'
(
    mdr_report_key UInt32,
    mdr_text_key UInt32,
    text_type_code LowCardinality(String) COMMENT 'String that describes the type of narrative contained within the text field',
    patient_sequence_number LowCardinality(String) COMMENT 'Number identifying this particular patient',
    text String CODEC(ZSTD(3)) COMMENT 'Narrative text or problem description',
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY mdr_report_key
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
