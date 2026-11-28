-- The filtered Third Eye feed: at most one representative chyron per channel per minute, chosen by
-- the Internet Archive's own algorithm from the raw readings in third_eye_chyrons. This is what the
-- archive posts to its Mastodon bot (https://mastodon.archive.org/@tv, formerly a Twitter bot,
-- which is why the source files are still called YYYY-MM-DD-tweets.tsv). From 7 September 2017.
--
-- It is derived data, and it is kept anyway, for two reasons. It is the clean version: where the raw
-- feed has sixty wobbling OCR readings of one chyron, this has the clearest one, often with the
-- chyron's second and third lines that the raw feed reads as separate rows. And it is the archive's
-- own curation, not ours - the selection cannot be recomputed from the raw table, because the
-- algorithm is not published and has changed over the years. It costs 3% of the raw table.
--
--     -- Hourly mentions of a word, per channel, in the clean feed.
--     SELECT toStartOfHour(time) AS h, channel, count()
--     FROM datasets.third_eye_toots WHERE text ILIKE '%hurricane%' GROUP BY h, channel ORDER BY h
--
-- Unlike the raw files, these are escaped as JSON strings - "\n" between the lines of a chyron,
-- \" for a quote, § for non-ASCII in the early years - and `text` is the decoded string, with
-- real newlines. About 1-2% of rows were cut off mid-escape by the source, ending in a single
-- backslash; that backslash is dropped and the rest decoded.
ATTACH TABLE datasets.third_eye_toots UUID '492629c9-e27f-5c5a-a7d8-c01322d1489b'
(
    channel LowCardinality(String),             -- BBCNEWS, CNNW, FOXNEWSW, MSNBCW (MSNOW from November 2025)
    time DateTime('UTC'),                       -- the minute, UTC; the seconds are always :00
    duration UInt32,                            -- seconds the chosen chyron was on screen within that minute
    `show` String,                              -- TV News Archive identifier, as in third_eye_chyrons
    show_offset UInt32,                         -- seconds into the recording, the number after /start/
    text String                                 -- the chyron, its lines separated by newlines
)
ENGINE = MergeTree
ORDER BY (channel, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
