-- Docker Hub accounts that publish the repositories in docker_hub_2020_images: 1,273,336 users and
-- organisations (the `dockerhubuser` table of the ICSME 2020 dump; CC BY 4.0). The profile fields
-- are what the account holder chose to make public, and most left them empty.
ATTACH TABLE datasets.docker_hub_2020_users UUID 'e40834ee-9632-55ad-b295-d8b9d9319b8d'
(
    username String COMMENT 'docker_hub_2020_images.publisher',
    uid Nullable(String),
    created_at Nullable(DateTime64(6, 'UTC')),
    full_name Nullable(String),
    location Nullable(String),
    company Nullable(String),
    profile_url Nullable(String),
    type LowCardinality(Nullable(String)) COMMENT 'User or Organization'
)
ENGINE = MergeTree
ORDER BY username
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
