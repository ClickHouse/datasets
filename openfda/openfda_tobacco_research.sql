-- openFDA research/tobacco*: four small FDA studies of tobacco use, flattened to one row per value.
ATTACH TABLE datasets.openfda_tobacco_research UUID '15a062a8-ac8e-547f-8407-3f135a991b21'
(
    study LowCardinality(String) COMMENT 'tobaccoharmmenthol, tobaccopreventionads, tobaccodigitalads or tobaccosmokefree',
    record UInt32 COMMENT 'Position of the record in the file of the study, from 1: a respondent, an advertisement or a web page',
    field LowCardinality(String) COMMENT 'Path of the value in the record',
    value String
)
ENGINE = MergeTree
ORDER BY (study, record, field)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
