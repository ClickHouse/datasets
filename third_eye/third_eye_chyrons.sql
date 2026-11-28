-- Every chyron the Internet Archive's Third Eye has read off the screens of BBC News, CNN, Fox News
-- and MSNBC since 25 August 2017, at about one row per second per channel.
--
-- A chyron is the "lower third": the strip of text under a newsreader that says what the channel
-- has decided the story is. It is not a caption - captions transcribe what is said, chyrons are
-- the editorial line written by the channel's own producers - and that is what makes it worth
-- having: the same minute on four channels, side by side, in the channels' own words.
--
--     -- What each channel led with at 15:00 UTC on 6 January 2021.
--     SELECT channel, any(text) FROM datasets.third_eye_chyrons
--     WHERE time BETWEEN '2021-01-06 15:00:00' AND '2021-01-06 15:00:59' GROUP BY channel
--
-- This is the raw feed, exactly as published in the archive's daily files: the output of OCR run
-- on the video about once a second, so a chyron that stays up for a minute appears as a run of
-- rows whose text wobbles - "ELIAN", "ELI/\N", "ELIAN" - and `duration` says how long each reading
-- held. Garbled rows are frequent and are the source, not a loading fault; nothing here cleans them,
-- because what counts as noise is the user's call. The curated one-per-minute version that feeds
-- the archive's Mastodon bot is third_eye_toots.
--
-- Backslashes in `text` are literal OCR output. The raw files do not escape anything, so they are
-- read as raw lines and split on the tab; "\N" here is a backslash and an N that the OCR saw, not
-- a NULL and not an escape.
--
-- Sorted by channel first because nearly every question here is "what did this channel say over
-- this period"; the time range then prunes inside each channel's run, and there are only four or
-- five channels, so a pure time-range query across all of them still reads only its own granules.
ATTACH TABLE datasets.third_eye_chyrons UUID '16877346-e2ad-58ac-8bf6-6bb6c7cd051b'
(
    -- Channel code as the TV News Archive names it: BBCNEWS, CNNW, FOXNEWSW, MSNBCW. MSNBC became
    -- MS NOW in November 2025 and the archive's code changed with it, to MSNOW - the same channel
    -- under two codes, kept as published.
    channel LowCardinality(String),
    time DateTime('UTC'),                       -- when the reading was taken, UTC, to the second
    duration UInt32,                            -- seconds this text stayed on screen unchanged
    -- The TV News Archive identifier of the programme the chyron appeared in, e.g.
    -- CNNW_20240531_230000_Erin_Burnett_OutFront: channel, the recording's start (UTC) and the
    -- programme title. https://archive.org/details/<show>/start/<show_offset> plays the moment.
    -- Empty for a handful of rows in 2017 whose file left it empty.
    `show` String,
    -- Seconds into that recording at which the clip starts - the number after /start/ in the
    -- source field. The archive rounds it down to a minute boundary, so it is where to start
    -- watching, not the exact second; 0 where the source gave no /start/ part at all.
    show_offset UInt32,
    text String                                 -- the OCR text, as read
)
ENGINE = MergeTree
ORDER BY (channel, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
