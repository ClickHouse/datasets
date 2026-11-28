-- The Library of Congress Classification as of 2016, in MARC: every class number or span, with
-- its caption and the chain of captions above it - the schedule a call number like QA76.73 is
-- read against. Join a bibliographic record's lc_call_number on its class letters and number.
--
-- MARC classification format: https://www.loc.gov/marc/classification/
ATTACH TABLE datasets.loc_marc_classification UUID 'e41130b2-fe45-5236-a12d-99b3ab78c2f2'
(
    collection LowCardinality(String) COMMENT 'Class',
    control_number String,
    control_number_identifier LowCardinality(String),
    latest_transaction Nullable(DateTime),
    leader String,
    record_status LowCardinality(String),
    record_type LowCardinality(String) COMMENT 'Leader/06, always w for classification data',
    lccn String,
    class_number String COMMENT '153 $a, or the span $a-$c: QA76.73, KBR984',
    caption String COMMENT '153 $j',
    hierarchy Array(String) COMMENT '153 $h, the captions above this one, broadest first',
    fields Array(Tuple(
        tag LowCardinality(String),
        ind1 String,
        ind2 String,
        subfields Array(Tuple(code LowCardinality(String), value String)))) CODEC(ZSTD(3)) COMMENT 'The whole record, every field in order'
)
ENGINE = MergeTree
ORDER BY class_number
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
