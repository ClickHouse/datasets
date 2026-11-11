-- 134.5 million posts from 4chan's /pol/ board, June 2016 to November 2019, each scored for
-- toxicity by Google's Perspective API.
--
-- This is the dataset released with Papasavva et al., *Raiders of the Lost Kek: 3.5 Years of
-- Augmented 4chan Posts from the Politically Incorrect Board* (ICWSM 2020), which is the
-- standard corpus for quantitative work on /pol/ - radicalisation, hate speech, the spread of
-- memes and conspiracy theories, and the board's documented influence on other platforms.
--
-- **What is in `com` is what /pol/ is.** The board is 4chan's "Politically Incorrect" forum and
-- the corpus contains, in volume, racism, antisemitism, misogyny and calls for violence, along
-- with the ordinary noise of an anonymous imageboard. The seven Perspective columns are the
-- reason the dataset exists in this form: they let the content be measured and filtered rather
-- than read. `WHERE toxicity > 0.8` is 7% of the corpus and it is worse than the average.
--
-- The scores are a classifier's opinion, not a fact. Perspective is known to over-score African
-- American English, reclaimed slurs and discussion *about* bigotry, and under-score the coded
-- language /pol/ specialises in. They are a research instrument with a published error profile;
-- treat a threshold as a sampling device, not a verdict.
--
-- Everyone is anonymous. `name` is "Anonymous" on 97.7% of posts and most of the rest is
-- `Sage`, `SAGE` or `OP` rather than anything identifying, `poster_id` is 4chan's
-- per-thread hash which identifies one person *within one thread* and nowhere else, and `trip`
-- is a self-chosen tripcode. `country` is a flag 4chan derives from the poster's IP and
-- displays on this board; the IP itself was never published.
--
-- Posts with no comment - 2% of them, an image and nothing else - have no Perspective scores,
-- which is why the seven columns are Nullable rather than zero.
ATTACH TABLE datasets.fourchan_pol_posts UUID 'e01745bf-c819-5515-a453-b9af248bc350'
(
    thread UInt64 COMMENT 'The post number of the thread this is in; equal to `no` for the opening post',
    no UInt64 COMMENT 'The post number, unique across the board',
    time DateTime('UTC') COMMENT 'When it was posted',
    com String COMMENT 'The comment, as 4chan serves it: HTML-escaped with <br>, <span class="quote"> and <a> markup. extractTextFromHTML() gives the prose',
    sub String COMMENT 'The subject line, opening posts only',
    name String COMMENT 'Anonymous on 97.7% of posts; Sage and OP account for most of the rest',
    trip String COMMENT 'A self-chosen tripcode, where the poster used one',
    poster_id String COMMENT 'The per-thread poster hash. Identifies one person within one thread and means nothing across threads',
    capcode LowCardinality(String) COMMENT 'Set when a moderator or administrator posted as one',
    country LowCardinality(String) COMMENT 'ISO 3166-1 alpha-2 of the flag 4chan showed, or XX. Derived by 4chan from an IP that is not published',
    country_name LowCardinality(String),
    troll_country LowCardinality(String) COMMENT 'The joke flag, where the poster chose one instead',
    since4pass UInt16 COMMENT 'The year the poster bought a 4chan Pass, where they chose to show it',
    filename String COMMENT 'The name the file had on the poster device',
    ext LowCardinality(String) COMMENT '.jpg, .png, .gif, .webm, .pdf, .swf',
    fsize UInt32 COMMENT 'Bytes. The files themselves are not in this dataset and 4chan deleted them years ago',
    md5 String COMMENT 'Base-64 MD5 of the attachment, which is how the same image is tracked across posts',
    width UInt16,
    height UInt16,
    filedeleted Bool COMMENT 'The attachment was removed after posting',
    spoiler Bool,
    toxicity Nullable(Float32) COMMENT 'Perspective API, 0 to 1. NULL where the post had no comment to score',
    severe_toxicity Nullable(Float32),
    inflammatory Nullable(Float32),
    profanity Nullable(Float32),
    insult Nullable(Float32),
    obscene Nullable(Float32),
    spam Nullable(Float32)
)
ENGINE = MergeTree
ORDER BY (thread, no)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
