-- The 3.3 million threads, one row each, with what 4chan recorded about the thread and the
-- toxicity of its posts summarised.
--
-- A /pol/ thread is short-lived by design: it is bumped to the top of the board by each reply
-- and falls off the last page when it stops being replied to, usually within hours. `archived`
-- marks the ones 4chan kept; most are simply gone, and this dataset is the record of them
-- because the authors were collecting while they existed.
--
-- `posts` is how many posts the collector actually captured; `replies` and `images` are the
-- counters 4chan reported. They can disagree - a thread that was still live when it was
-- captured, or one where posts were deleted by moderators between the two.
--
-- The toxicity columns are computed over the thread's own posts at load time, so the common
-- questions - which threads were worst, did a thread get worse as it went on - need no
-- aggregation over the 134 million rows in `fourchan_pol_posts`.
ATTACH TABLE datasets.fourchan_pol_threads UUID 'ededd87b-e76c-5a89-aa40-8f1f06d3d3a1'
(
    thread UInt64 COMMENT 'The opening post number, which names the thread',
    created DateTime('UTC') COMMENT 'When the opening post was made',
    last_post DateTime('UTC') COMMENT 'The newest post captured in it',
    subject String,
    semantic_url String COMMENT 'The slug 4chan built from the subject or the first line',
    posts UInt32 COMMENT 'Posts captured in this thread',
    replies UInt32 COMMENT 'The reply count 4chan reported',
    images UInt32,
    unique_ips UInt32 COMMENT 'Distinct posters, reported by 4chan only while a thread was live',
    sticky Bool COMMENT 'Pinned to the top of the board by a moderator',
    closed Bool,
    archived Bool COMMENT 'Kept by 4chan rather than falling off the board',
    archived_on Nullable(DateTime('UTC')),
    bumplimit Bool COMMENT 'Reached the reply limit and stopped bumping',
    imagelimit Bool,
    country LowCardinality(String) COMMENT 'The flag on the opening post',
    mean_toxicity Nullable(Float32) COMMENT 'Mean Perspective TOXICITY over the posts of this thread that had a comment',
    max_toxicity Nullable(Float32)
)
ENGINE = MergeTree
ORDER BY thread
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
