-- Doubts the Open Gauquelin Database records about its own data: 2,327 names, dates and timezones
-- to be checked. opengauquelin.org, CC BY-SA 4.0.
ATTACH TABLE datasets.gauquelin_issues UUID '35b7d21c-6ab9-5aa7-addd-4060bca1d3e6'
(
    id UInt32,
    person_id UInt32 COMMENT 'gauquelin_persons.id',
    person_slug String,
    type LowCardinality(String) COMMENT 'name, date, date-g55 or tzo (timezone offset)',
    description String,
    projects Array(LowCardinality(String)) COMMENT 'The clean-up projects it is assigned to'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
