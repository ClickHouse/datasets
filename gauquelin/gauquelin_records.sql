-- What each source file says about each person: 36,555 records behind gauquelin_persons, with the
-- original fields untouched in `raw` - the Gauquelins' published series (a1-a6, d6, d10, e1, e3), their
-- 1955 book (g55), Arno Mueller's lists (afd1-afd5), and the skeptics' tests of the Mars effect
-- (cfepp-final3, rawlins-ertel-irving), all compiled for athletes by Suitbert Ertel (3a_sports).
-- opengauquelin.org, CC BY-SA 4.0.
ATTACH TABLE datasets.gauquelin_records UUID '6b67b1ac-0be3-5343-a03f-202a57ae4772'
(
    source LowCardinality(String) COMMENT 'gauquelin_sources.slug, or the name of a correction file',
    person_id UInt32 COMMENT 'gauquelin_persons.id',
    person_slug String,
    seq UInt8 COMMENT 'Order in which the records were merged into the person, from 1',
    imported_at DateTime('UTC') COMMENT 'When the source built this release',
    command LowCardinality(String) COMMENT 'The step of the gauquelin5 program that read it',
    raw Map(LowCardinality(String), String) COMMENT 'The record as published; the keys differ by source',
    changes String COMMENT 'JSON: what the record set or changed in the person'
)
ENGINE = MergeTree
ORDER BY (source, person_id, seq)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
