-- What was on the screen: one row per slide, or other picture with text, as read by OCR.
-- Only keyframes are read, one every 5 to 10 seconds, so a slide shown for less can be missing and
-- the times are that precise. A slide that is shown again later is another row.
ATTACH TABLE datasets.conference_talks_slides UUID 'ff47e2ed-09b6-509c-a880-de11b831313e'
(
    talk_id String,
    start Float32 COMMENT 'The first keyframe that shows it, in seconds from the start of the recording',
    end Float32 COMMENT 'The last keyframe that shows it',
    text String COMMENT 'The lines joined with newlines, top to bottom. It includes what else is in the picture: logos, menus, name tags',
    lines Array(String),
    confidence Array(Float32) COMMENT 'OCR confidence of each line, 0.6 to 1; lines below that are dropped',
    boxes Array(Tuple(left UInt16, top UInt16, right UInt16, bottom UInt16)) COMMENT 'Where each line is, in a picture scaled to fit 1920 by 1080',
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (talk_id, start)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
