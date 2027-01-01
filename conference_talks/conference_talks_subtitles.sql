-- The subtitles that the conferences published themselves: about one in eight talks of media.ccc.de, mostly
-- corrected by hand by volunteers and often in several languages, and FOSDEM's automatic ones since 2025.
ATTACH TABLE datasets.conference_talks_subtitles UUID '83cb399d-f41d-5995-90ca-5072c3c521c9'
(
    talk_id String,
    language LowCardinality(String) COMMENT 'ISO 639-3, as the source states it',
    url String COMMENT 'The subtitle file',
    state LowCardinality(String) COMMENT 'ccc only: complete, or how far the volunteers got',
    start Float32 COMMENT 'Seconds from the start of the recording',
    end Float32,
    text String,
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (talk_id, language, url, start)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
