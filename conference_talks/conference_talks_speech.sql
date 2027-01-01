-- What was said: one row per sentence, or per pause where a sentence runs on, with the time of every word.
-- Made with Whisper large-v3-turbo from the audio of each recording in conference_talks.
ATTACH TABLE datasets.conference_talks_speech UUID '7e497403-8eb0-521a-af5d-af9ee475a0ab'
(
    talk_id String,
    start Float32 COMMENT 'Seconds from the start of the recording',
    end Float32,
    language LowCardinality(String) COMMENT 'Of the whole talk, ISO 639-1',
    text String,
    words Array(String) COMMENT 'The words of text, with their punctuation',
    word_start Array(Float32),
    word_end Array(Float32),
    probability Array(Float32) COMMENT 'How sure Whisper was of each word, 0 to 1',
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (talk_id, start)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
