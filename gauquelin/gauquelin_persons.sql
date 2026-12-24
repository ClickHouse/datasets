-- The Open Gauquelin Database: 25,869 people whose births were used to test astrology, most of
-- them with the time from the birth certificate. One row per person, merged by the source from the
-- files in gauquelin_records. opengauquelin.org, CC BY-SA 4.0.
-- Dates before 1900 need a ClickHouse whose Date32 reaches them (26.12 does).
ATTACH TABLE datasets.gauquelin_persons UUID 'afff9f02-3c23-5612-94ca-9ada1dfe3f63'
(
    id UInt32,
    slug String COMMENT 'family-given-birth date; the page is https://opengauquelin.org/person/<slug>',
    family_name String COMMENT 'Gauquelin-A6-207 and the like where the published file had no name',
    given_name String,
    nobiliary_particle LowCardinality(String),
    official_family_name String COMMENT 'As on the birth certificate, where it differs',
    official_given_name String,
    known_as String COMMENT 'Stage or pen name',
    other_names Array(String),
    spouse_names Array(String),
    sex LowCardinality(String) COMMENT 'M, F, or empty: 78% are not stated',
    occupations Array(LowCardinality(String)) COMMENT 'gauquelin_groups.slug',
    groups Array(LowCardinality(String)) COMMENT 'The published samples this person belongs to: gauquelin_groups.slug of type history',
    birth_date Nullable(Date32) COMMENT 'Local date; the UT date where only that was published. NULL for four typing errors',
    birth_time_known Bool,
    birth_julian_day Nullable(Float64) COMMENT 'Moment of birth, UT. NULL when the time or its offset is unknown',
    birth_local String COMMENT 'Local date and time, as in the source',
    birth_ut String COMMENT 'Universal time, as in the source',
    birth_utc_offset LowCardinality(String) COMMENT 'Local minus UT, as in the source; to the second where local mean time applied',
    birth_place String,
    birth_country LowCardinality(String) COMMENT 'ISO 3166 code of the present-day country',
    birth_admin2 LowCardinality(String) COMMENT 'Département, province or state',
    birth_admin3 LowCardinality(String) COMMENT 'Arrondissement of Paris or Lyon',
    birth_longitude Nullable(Float64) COMMENT 'Degrees east. As in the source, one impossible value included',
    birth_latitude Nullable(Float64),
    birth_geonames_id Nullable(UInt32),
    birth_note LowCardinality(String),
    death_date Nullable(Date32) COMMENT 'Set for five people',
    death_place LowCardinality(String),
    death_country LowCardinality(String),
    trust Nullable(UInt8) COMMENT 'Reliability: 2 birth certificate, 4 another document, 5 to be checked',
    ids_in_sources Map(LowCardinality(String), String) COMMENT 'Source file -> number in it',
    partial_ids Map(LowCardinality(String), String) COMMENT 'Collection -> id, e.g. lerrcp -> A1-514, wd -> Wikidata',
    notes Array(String),
    birth_certificate String COMMENT 'JSON transcription of the birth certificate, for 69 people'
)
ENGINE = MergeTree
ORDER BY slug
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
