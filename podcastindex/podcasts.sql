-- Every podcast feed the Podcast Index knows about: 4.7 million RSS feeds with their title,
-- description, categories, language, artwork, hosting provider, episode count and the dates of
-- their oldest and newest episodes.
--
-- This is a feed index, not an episode index. There is one row per feed and no table of
-- episodes; what the index keeps of the episodes is the count, the two boundary dates and the
-- URL and duration of the most recent enclosure.
--
-- Column names are the source's, with camelCase turned into snake_case - `itunesId` is
-- `itunes_id`, `newestItemPubdate` is `newest_item_pubdate`. One shape is different: the source
-- has ten columns `category1` to `category10`, mostly empty, and they are an array here. The
-- empty slots are dropped, so `categories` is dense and `length(categories)` is the number of
-- categories a feed actually has. Ten were available; five is the most anything uses.
--
-- The timestamps are seconds since the epoch in the source and `DateTime` here, with one repair:
-- a handful of `last_update` values are negative (the smallest is -7200, two hours before the
-- epoch) and would wrap to 2106, so they are clamped to zero. Zero also means "not known" in
-- `newest_item_pubdate` and `oldest_item_pubdate`, which is why those are not nullable - the
-- source does not distinguish either.
--
-- Sorted by hosting provider rather than by id. `host` is the domain the feed is served from, so
-- sorting on it puts the feeds of one provider together, and their URLs, artwork URLs and
-- generator strings then share long prefixes: 1.09 GiB against 1.22 GiB for the same columns
-- sorted by id, measured 2026-11-22. Four and a half million rows is small enough that a lookup
-- by id reads the whole column either way.
--
-- `dead` is 0 in every row of the published snapshot - the index keeps dead feeds but does not
-- export them. The column is kept so that a future snapshot which does export them needs no
-- schema change.
--
-- `id` and `podcast_id` are identical in every row (checked on 4,762,560). Both are kept because
-- the API exposes both and a future divergence would otherwise be invisible.
ATTACH TABLE datasets.podcasts UUID '6ae78a5b-b6a8-5d12-a597-8de32c4c4b48'
(
    id UInt32,
    url String,
    title String,
    last_update DateTime,
    link String,
    last_http_status UInt16,
    dead UInt8,
    content_type LowCardinality(String),
    itunes_id UInt64,
    original_url String,
    itunes_author String,
    itunes_owner_name String,
    explicit UInt8,
    image_url String,
    itunes_type LowCardinality(String),
    generator String,
    newest_item_pubdate DateTime,
    language LowCardinality(String),
    oldest_item_pubdate DateTime,
    episode_count UInt32,
    popularity_score UInt8,
    priority Int8,
    created_on DateTime,
    update_frequency UInt8,
    chash String,
    host String,
    newest_enclosure_url String,
    podcast_guid String,
    description String,
    categories Array(LowCardinality(String)),
    newest_enclosure_duration Int32,
    podcast_id UInt32,
    duplicate_of UInt32
)
ENGINE = MergeTree
ORDER BY (host, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
