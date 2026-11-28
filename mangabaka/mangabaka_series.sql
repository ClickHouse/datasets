-- Every manga, manhwa, manhua, light novel and OEL comic in MangaBaka's catalogue, one row per
-- series, with titles in every language, authors, publishers, tags, publication dates, chapter
-- and volume counts, ratings, and the series' ids on AniList, MyAnimeList, MangaUpdates, Kitsu,
-- Anime-Planet, Shikimori and Anime News Network. CC BY-NC-SA 4.0: see LICENSE-mangabaka.txt.
--
-- 260,526 of the rows are merge stubs (state = 'merged'), records that were folded into another
-- series and point at it through merged_with. Almost every query wants state = 'active'.
--
-- The nested parts are arrays of named tuples: ARRAY JOIN them, or use arrayExists/arrayFilter.
ATTACH TABLE datasets.mangabaka_series UUID 'ca045d6f-e8f6-5701-8e94-7fdecf2bb025'
(
    id UInt32 COMMENT 'https://mangabaka.org/<id>',
    state LowCardinality(String) COMMENT 'active, merged or deleted',
    merged_with Nullable(UInt32) COMMENT 'For a merged row, the series it was merged into',
    title String,
    native_title Nullable(String),
    romanized_title Nullable(String),
    type LowCardinality(String) COMMENT 'manga, manhwa, manhua, novel, oel or other',
    status LowCardinality(String) COMMENT 'completed, releasing, hiatus, cancelled, upcoming or unknown',
    content_rating LowCardinality(String) COMMENT 'safe, suggestive, erotica or pornographic',
    original_language LowCardinality(Nullable(String)),
    year Nullable(Int16),
    published_start_date Nullable(Date32),
    published_start_date_is_estimated Nullable(Bool),
    published_end_date Nullable(Date32),
    published_end_date_is_estimated Nullable(Bool),
    is_licensed Bool COMMENT 'Has an official English licence',
    has_anime Bool,
    anime_start Nullable(String) COMMENT 'Where the anime adaptation starts, free text: Vol 1, Chap 1',
    anime_end Nullable(String),
    final_volume Nullable(String),
    final_chapter Nullable(String),
    total_chapters Nullable(String),
    rating Nullable(Float64) COMMENT 'MangaBaka''s combined rating, 0-100',
    popularity_global Nullable(UInt32) COMMENT 'Rank among all series; NULL for merged rows',
    popularity_type Nullable(UInt32) COMMENT 'Rank among series of the same type',
    popularity_global_history Map(LowCardinality(String), UInt32) COMMENT 'The global rank 1d, 1w, 1mo, 3mo, 6mo and 1y ago',
    popularity_type_history Map(LowCardinality(String), UInt32),
    authors Array(String),
    artists Array(String),
    genres Array(LowCardinality(String)),
    tags Array(String) COMMENT 'Tag names; tags_v2 has the same tags with ids and weights',
    tags_v2 Array(Tuple(
        id UInt32,
        name String,
        weight LowCardinality(String),
        is_spoiler Bool,
        is_explicit Bool,
        implied_by_tag_ids Array(UInt32))) COMMENT 'The per-series part of each tag; the rest is in mangabaka_tags',
    titles Array(Tuple(
        title String,
        language LowCardinality(String),
        traits Array(LowCardinality(String)),
        is_primary Bool,
        note Nullable(String))),
    secondary_titles Array(Tuple(
        language LowCardinality(String),
        type LowCardinality(String),
        title String,
        note Nullable(String))) COMMENT 'The older alternative-title list, kept as published; titles supersedes it',
    publishers Array(Tuple(
        id UInt32,
        name String,
        type LowCardinality(String),
        language LowCardinality(Nullable(String)),
        note Nullable(String),
        canonical_url String)),
    links Array(String),
    links_v2 Array(Tuple(
        id String,
        url String,
        name String,
        name_display String,
        type LowCardinality(String),
        language LowCardinality(String))),
    relationships Map(LowCardinality(String), Array(UInt32)) COMMENT 'The older relation lists by kind; relationships_v2 supersedes it',
    relationships_v2 Array(Tuple(
        id String,
        to_series_id UInt32,
        relation_type LowCardinality(String),
        chronology LowCardinality(String),
        is_manual Bool,
        note Nullable(String),
        published_start_date Nullable(Date32))),
    sources Array(Tuple(
        site LowCardinality(String),
        id String,
        rating Nullable(Float64),
        rating_normalized Nullable(UInt8),
        cover Nullable(String),
        last_updated_at Nullable(DateTime64(3, 'UTC')))) COMMENT 'The series on each upstream site that has it, with that site''s rating',
    description Nullable(String),
    cover_url Nullable(String),
    cover_width Nullable(UInt32),
    cover_height Nullable(UInt32),
    cover_size Nullable(UInt64),
    cover_format LowCardinality(Nullable(String)),
    cover_blurhash Nullable(String),
    cover_thumbhash Nullable(String),
    canonical_url String,
    last_updated_at DateTime64(3, 'UTC')
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
