-- Every tag of every repository in docker_hub_2020_images, one row per tag and platform:
-- 30,896,696 rows (the `tag` table of the ICSME 2020 dump; CC BY 4.0).
--
-- A multi-platform tag has a row per image in its manifest list (amd64, arm/v7, windows, ...),
-- each with its own digest and size. A tag Docker Hub listed without image details has one row with
-- NULL architecture, os and image_size (535,240 rows); digest_sha is NULL on 1,056,868 rows.
--
-- What is not here: `tag_id`, NULL in every row of the source.
ATTACH TABLE datasets.docker_hub_2020_tags UUID '324c6578-8141-54ea-8e51-71fb5ba35136'
(
    id UInt32 COMMENT 'the data set''s own row id; docker_hub_2020_images.tags lists them',
    image_name String COMMENT 'docker_hub_2020_images.image_name',
    tag_name String,
    full_size Int64 COMMENT 'bytes, compressed, as Docker Hub reports the tag; -1 (unknown) on 165 rows, 0 on 6,608,088',
    last_updated Nullable(DateTime64(6, 'UTC')) COMMENT 'last push of the tag',
    last_updater_username String,
    last_updater_id String,
    creator_id String,
    architecture LowCardinality(Nullable(String)) COMMENT 'amd64, arm, arm64, ...; '''' on 10,768 rows',
    variant LowCardinality(Nullable(String)) COMMENT 'v6, v7, v8 for arm',
    digest_sha Nullable(String) COMMENT 'sha256 digest of this platform''s image manifest',
    os LowCardinality(Nullable(String)) COMMENT 'linux or windows; '''' on 531,618 rows',
    os_features LowCardinality(Nullable(String)),
    os_version LowCardinality(Nullable(String)) COMMENT 'Windows images only',
    image_size Nullable(Int64) COMMENT 'bytes, compressed, of this platform''s image; -1 on the same 165 rows',
    repository_id String COMMENT 'Docker Hub''s internal repository id',
    image_id String COMMENT 'Docker Hub''s internal id of the tag'
)
ENGINE = MergeTree
ORDER BY (image_name, tag_name, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
