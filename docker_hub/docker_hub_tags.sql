-- The tags of Docker Hub repositories and what they pointed at: one row each time the collector
-- finds a tag at a digest and push time it has not recorded before.
--
-- So a tag that never moves has one row, and `latest` on a busy repository has a row per push the
-- collector saw: this is the history Docker Hub itself does not keep. `via` says how the row was
-- found: `live` from the newest tags of a repository right after the feed showed it pushed,
-- `backfill` from a full read of a repository's tags. A live read takes the 100 most recently
-- pushed tags and keeps paging while every one of them is new.
--
-- `images` is the tag's manifest list as Docker Hub reports it, one element per platform; a
-- single-platform tag has one. Layers are in docker_hub_layers, by images.digest.
ATTACH TABLE datasets.docker_hub_tags UUID '9123786f-d0d5-5634-aa7d-a467e9866452'
(
    repo String,
    tag String,
    tag_last_pushed DateTime64(6, 'UTC') COMMENT '1970-01-01 where Docker Hub gives none',
    digest String COMMENT 'digest of what the tag points at: the manifest list / OCI index for a multi-platform tag',
    media_type LowCardinality(String),
    content_type LowCardinality(String),
    first_seen_at DateTime('UTC') COMMENT 'when the collector recorded this (tag, digest, push)',
    via LowCardinality(String) COMMENT 'live or backfill',
    tag_id UInt64 COMMENT 'Docker Hub''s id of the tag',
    last_updated Nullable(DateTime64(6, 'UTC')),
    last_updater_username LowCardinality(String),
    full_size Int64 COMMENT 'bytes, compressed, as Docker Hub reports the tag',
    tag_status LowCardinality(String) COMMENT 'active or inactive',
    tag_last_pulled Nullable(DateTime64(6, 'UTC')) COMMENT 'as of first_seen_at',
    images Nested
    (
        digest String,
        architecture LowCardinality(String),
        variant LowCardinality(String),
        os LowCardinality(String),
        os_version LowCardinality(String),
        size Int64,
        status LowCardinality(String),
        last_pushed Nullable(DateTime64(6, 'UTC')),
        last_pulled Nullable(DateTime64(6, 'UTC'))
    )
)
ENGINE = ReplacingMergeTree
ORDER BY (repo, tag, tag_last_pushed, digest)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
