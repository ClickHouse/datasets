-- openFDA drug/label: the text of every drug label, one row per section.
ATTACH TABLE datasets.openfda_drug_label_sections UUID '4873fd39-a2cf-5af2-a72f-5ec2e0053cc6'
(
    section LowCardinality(String) COMMENT 'Name of the field in openFDA, such as boxed_warning. Those that end with _table have the tables of a section as HTML',
    set_id String COMMENT 'set_id in openfda_drug_labels',
    n UInt16 COMMENT 'Position within the sections of this name in the label, from 1',
    text String CODEC(ZSTD(3)),
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (section, set_id, n)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
