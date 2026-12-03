-- POLECAT: 2.2 million political events machine-coded from news in seven languages, 2018 to mid
-- 2024 - the successor to ICEWS (icews_events), in the PLOVER ontology rather than CAMEO.
--
-- The POLitical Event Classification, Attributes, and Types dataset is produced by the NGEC coder
-- for the US government's successor to ICEWS. An event is an actor doing something to a
-- recipient, typed by PLOVER's 16 event types (ACCUSE, COERCE, ASSAULT, AGREE, ...), with a mode
-- refining the type (COERCE/arrest, PROTEST/demo), contexts (military, election, ...), and the
-- quad code (verbal or material, cooperation or conflict).
--
--     SELECT event_type, count() AS events, round(avg(event_intensity), 2) AS mean_intensity
--     FROM datasets.polecat_events GROUP BY event_type ORDER BY events DESC
--
-- Multi-valued fields are as published: an event with several actors lists them separated by
-- '; ' (actor_country, actor_cow and the rest follow the same order), and the story_* fields list
-- the people, organisations and places named in the source story separated by ' | '. 'None' in
-- the source is '' here.
--
-- The Dataverse record has not changed since 2024-08-16, and its 2024 file ends mid-year.
--
-- License: CC0 1.0 (public domain dedication), as stated on the Dataverse record. Cite: POLECAT
-- Weekly Data, Harvard Dataverse, doi:10.7910/DVN/AJGVIT.
ATTACH TABLE datasets.polecat_events UUID '7ec5aa02-8c41-50a0-a621-290d586f795f'
(
    event_id String COMMENT 'Story id and event type, e.g. 20181224-8894-0143adc7f3af_COERCE_arrest',
    event_date Date,
    event_type LowCardinality(String) COMMENT 'PLOVER event type, e.g. ACCUSE, COERCE, ASSAULT, AGREE',
    event_mode LowCardinality(String) COMMENT 'Refinement of the type, e.g. arrest, demo',
    event_intensity Float32 COMMENT 'Hostility (negative) to cooperation (positive), PLOVER scale',
    quad_code LowCardinality(String) COMMENT 'VERBAL or MATERIAL, COOPERATION or CONFLICT',
    contexts String COMMENT 'e.g. military, election, diplomatic; several separated by |',
    actor_name String,
    actor_country String,
    actor_cow String COMMENT 'Correlates of War country code(s)',
    primary_actor_sector LowCardinality(String),
    actor_sectors String,
    actor_title String,
    actor_name_raw String COMMENT 'The actor as written in the story',
    wikipedia_actor_id String,
    recipient_name String,
    recipient_country String,
    recipient_cow String,
    primary_recipient_sector LowCardinality(String),
    recipient_sectors String,
    recipient_title String,
    recipient_name_raw String,
    wikipedia_recipient_id String,
    placename String,
    city String,
    district String,
    province String,
    country LowCardinality(String) COMMENT 'ISO 3166-1 alpha-3 of where the event happened',
    latitude Nullable(Float64),
    longitude Nullable(Float64),
    geonames_id Nullable(UInt64),
    raw_placename String,
    feature_type LowCardinality(String) COMMENT 'GeoNames feature code of the place, e.g. PCLI a country, PPL a populated place',
    source LowCardinality(String) COMMENT 'The news outlet',
    publication_date Date,
    story_people String,
    story_organizations String,
    story_locations String,
    language LowCardinality(String),
    version LowCardinality(String) COMMENT 'The coder run that produced the event',
    source_file LowCardinality(String) COMMENT 'The Dataverse file the row came from'
)
ENGINE = MergeTree
ORDER BY (event_date, event_type)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
