-- The Library of Congress name and subject authorities as of 2016: the controlled headings
-- libraries everywhere use to name people, organisations, places and topics the same way - about
-- 9 million names (LCNAF) and 400,000 subject headings (LCSH, with genre/form terms), each with
-- its variant forms and the sources it was established from.
--
-- `heading` is the authorised form; `see_from` the forms that refer to it (4XX: "Twain, Mark"
-- from "Clemens, Samuel Langhorne"), `see_also` related headings (5XX: broader and narrower terms
-- for subjects). `fields` is the whole record, as in loc_marc_bibliographic.
--
-- MARC authority format: https://www.loc.gov/marc/authority/
ATTACH TABLE datasets.loc_marc_authorities UUID '56490f1a-3488-51cf-9e7b-8fe8135933cb'
(
    collection LowCardinality(String) COMMENT 'Names or Subjects',
    control_number String COMMENT '001: n 79021164 for a name, sh 85076502 for a subject',
    control_number_identifier LowCardinality(String),
    latest_transaction Nullable(DateTime),
    leader String,
    record_status LowCardinality(String) COMMENT 'Leader/05: n new, c corrected, d deleted, s/x replaced',
    record_type LowCardinality(String) COMMENT 'Leader/06, always z for authority data',
    lccn String COMMENT '010 $a',
    heading_tag LowCardinality(String) COMMENT '100, 110, 111, 130, 150, 151, 155...',
    heading_type LowCardinality(String) COMMENT 'personal, corporate, meeting, uniform title, topical, geographic, genre/form...',
    heading String COMMENT 'The authorised heading, subdivisions after " -- "',
    see_from Array(String) COMMENT '4XX: variant forms that refer to the heading',
    see_also Array(String) COMMENT '5XX: related headings',
    sources Array(String) COMMENT '670 $a: where the heading was found',
    fields Array(Tuple(
        tag LowCardinality(String),
        ind1 String,
        ind2 String,
        subfields Array(Tuple(code LowCardinality(String), value String)))) CODEC(ZSTD(3)) COMMENT 'The whole record, every field in order',

    INDEX heading_idx heading TYPE bloom_filter GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (collection, control_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
