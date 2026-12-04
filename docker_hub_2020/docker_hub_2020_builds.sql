-- Docker Hub automated builds of the repositories in docker_hub_2020_images: 2,952,148 builds
-- (the `build` table of the ICSME 2020 dump; CC BY 4.0). Only repositories that used Docker Hub's
-- own build service have any, and Docker Hub kept a limited history per repository.
ATTACH TABLE datasets.docker_hub_2020_builds UUID '3f4c81a5-ea53-5c54-a497-f6e169712c45'
(
    id UInt32 COMMENT 'the data set''s own row id; docker_hub_2020_images.builds lists them',
    image_name String COMMENT 'docker_hub_2020_images.image_name',
    build_tag Nullable(String) COMMENT 'the tag the build produced',
    commit_sha Nullable(String) COMMENT 'the source commit that triggered it',
    created_at DateTime('UTC'),
    started_at DateTime('UTC'),
    ended_at DateTime('UTC'),
    source_repo Nullable(String) COMMENT 'owner/name of the source repository',
    state LowCardinality(String) COMMENT 'Success, Failed, ...',
    build_code Nullable(String),
    user String COMMENT 'Docker Hub user who set the build up',
    uuid String
)
ENGINE = MergeTree
ORDER BY (image_name, created_at, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
