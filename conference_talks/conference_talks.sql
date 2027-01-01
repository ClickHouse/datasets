-- Talks of media.ccc.de and FOSDEM: one row per recording. The transcript is in conference_talks_speech,
-- the text read off the video in conference_talks_slides, and the subtitles the conferences published
-- themselves in conference_talks_subtitles; all join on talk_id.
ATTACH TABLE datasets.conference_talks UUID 'c1c69d3c-8fa9-517b-a8da-71f8173ab635'
(
    talk_id String COMMENT 'ccc/<guid of the event> or fosdem/<path of the recording without its extension>',
    source LowCardinality(String) COMMENT 'ccc or fosdem',
    conference LowCardinality(String) COMMENT 'As the source calls it: 38C3: Illegal Instructions, FOSDEM 2026',
    title String COMMENT 'For a FOSDEM recording that is in no schedule, the name of its file',
    subtitle String,
    speakers Array(String),
    date Date COMMENT 'Day of the talk; the day of release where that is all there is; 1970-01-01 if unknown',
    track LowCardinality(String) COMMENT 'FOSDEM track or developer room; empty for ccc, see tags',
    tags Array(LowCardinality(String)) COMMENT 'ccc only',
    description String COMMENT 'The abstract, as published, with its markup',
    url String COMMENT 'Page of the talk. On media.ccc.de, #t=<seconds> opens it at that moment',
    video_url String COMMENT 'The file that was transcribed',
    duration UInt32 COMMENT 'Seconds, measured',
    width UInt16,
    height UInt16,
    stated_language LowCardinality(String) COMMENT 'ISO 639-3, from the source. FOSDEM has none, so English is assumed',
    language LowCardinality(String) COMMENT 'ISO 639-1, the language it was transcribed as; empty if there is no speech',
    language_probability Float32 COMMENT 'Of the language Whisper heard',
    speech_seconds Float32 COMMENT 'Length of the parts with a voice in them',
    sentences UInt32 COMMENT 'Rows in conference_talks_speech',
    slides UInt32 COMMENT 'Rows in conference_talks_slides',
    views UInt32 COMMENT 'ccc only, when the list was fetched',
    license LowCardinality(String) COMMENT 'CC BY 4.0 and so on; empty if none was found',
    license_source LowCardinality(String) COMMENT 'file: metadata of the video; site: the conference''s statement for that year; screen: read off the last slides',
    withheld Bool COMMENT 'The license forbids derivatives, so the transcript and the slides are left out',
    transcribed DateTime
)
ENGINE = MergeTree
ORDER BY (source, date, talk_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
