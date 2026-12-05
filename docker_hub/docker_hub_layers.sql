-- The layers of Docker Hub images: one row per platform image digest, with each layer's digest,
-- compressed size and the build instruction that made it, as Docker Hub's tag images endpoint
-- reports them.
--
-- An image digest is content-addressed, so it is read once, from the first (repository, tag) the
-- collector found it under; the same image under other tags and repositories joins by digest
-- (docker_hub_tags.images.digest). Read for tags found live; a backfilled tag's images are read
-- only as the budget allows.
--
-- layers.digest is the sha256 of the compressed layer, layers.size its bytes, layers.instruction
-- the Dockerfile step as the image history records it. A layer with no digest is an empty one -
-- an ENV, CMD or LABEL step - and is kept, because the instruction is the image's history.
ATTACH TABLE datasets.docker_hub_layers UUID '1d223244-fa66-5fb8-b83c-a8867cb5b52f'
(
    digest String COMMENT 'the platform image manifest digest',
    repo String COMMENT 'where it was first found',
    tag String,
    observed_at DateTime('UTC'),
    architecture LowCardinality(String),
    variant LowCardinality(String),
    os LowCardinality(String),
    size Int64 COMMENT 'compressed bytes, all layers',
    last_pushed Nullable(DateTime64(6, 'UTC')),
    layers Nested
    (
        digest String,
        size Int64,
        instruction String
    )
)
ENGINE = ReplacingMergeTree
ORDER BY digest
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
