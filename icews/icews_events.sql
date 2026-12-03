-- ICEWS: 20 million political events machine-coded from news, 1995-01-01 to 2023-04-10 - who did
-- what to whom, where and when, in the CAMEO event ontology.
--
-- The Integrated Crisis Early Warning System was built for DARPA and run by Lockheed Martin and
-- BBN (later Raytheon BBN). Its coder (BBN ACCENT) reads news stories sentence by sentence and
-- emits an event when one actor does something to another: Russia "accuses" Ukraine, a police
-- force "arrests" protesters, two governments "sign a formal agreement". Each event carries a
-- CAMEO code for the action and a Goldstein-scale intensity from -10 (most hostile) to +10 (most
-- cooperative).
--
--     -- Monthly cooperation and conflict between two countries.
--     SELECT toStartOfMonth(event_date) AS month, count() AS events, round(avg(intensity), 2) AS mean_intensity
--     FROM datasets.icews_events
--     WHERE source_country = 'Russian Federation' AND target_country = 'Ukraine'
--     GROUP BY month ORDER BY month
--
-- These are coded reports, not verified facts: one real-world event reported by many outlets
-- becomes many events here, and coverage follows the news sources the programme licensed, which
-- changed over the years. Count trends with care.
--
-- event_id is unique within a source file but not across them: the 2014 file, released in 2016,
-- reuses 145,312 ids of the 2007, 2009 and 2013 files for different events. (source_file,
-- event_id) is the key. The 2021 and 2022 files repeat 13,735 rows exactly; those were loaded once.
-- CAMEO codes in 2020-2022 lost their leading zero in the source ('10' for '010') and have it
-- back here. The programme ended in April 2023; POLECAT (polecat_events) is its successor.
--
-- License: not open. (c) 2015 Lockheed Martin Corporation and BBN-Raytheon, all rights reserved;
-- may only be used and copied for research and educational purposes, not for any commercial
-- purpose. Redistributed under those terms; the text is in icews/LICENSE-icews.txt. Cite: Boschee
-- et al., ICEWS Coded Event Data, Harvard Dataverse, doi:10.7910/DVN/28075.
ATTACH TABLE datasets.icews_events UUID 'd38b8fde-3f6f-5128-b679-0d2fcf7170b4'
(
    event_id UInt64 COMMENT 'Unique within a source file only; see the table comment',
    event_date Date,
    source_name String COMMENT 'The actor doing something: a person, an organisation or a country',
    source_sectors Array(String) COMMENT 'The source actor''s sectors, e.g. Government, Executive, Military',
    source_country LowCardinality(String),
    event_text LowCardinality(String) COMMENT 'The CAMEO action in words, e.g. Make statement, Arrest, detain',
    cameo_code LowCardinality(String) COMMENT 'CAMEO action code, 3 or 4 digits; the first two are the root (01-20)',
    intensity Float32 COMMENT 'Goldstein scale: -10 most hostile to +10 most cooperative',
    target_name String,
    target_sectors Array(String),
    target_country LowCardinality(String),
    story_id UInt64 COMMENT 'The news story the event was coded from',
    sentence_number UInt16 COMMENT 'The sentence of the story',
    publisher LowCardinality(String),
    city String,
    district String,
    province String,
    country LowCardinality(String) COMMENT 'Where the event happened',
    latitude Nullable(Float64),
    longitude Nullable(Float64),
    source_file LowCardinality(String) COMMENT 'The Dataverse file the row came from'
)
ENGINE = MergeTree
ORDER BY (event_date, source_country, target_country)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
