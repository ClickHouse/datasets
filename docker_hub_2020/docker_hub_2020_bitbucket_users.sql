-- Bitbucket accounts that own the repositories in docker_hub_2020_repositories: 2,601 profiles (the
-- `bitbucketuser` table of the ICSME 2020 dump; CC BY 4.0).
ATTACH TABLE datasets.docker_hub_2020_bitbucket_users UUID '6322ea0d-9d0a-512a-9d0f-2898d5af25c9'
(
    username String,
    user_id String,
    user_type LowCardinality(String),
    name String,
    created_at Nullable(DateTime('UTC'))
)
ENGINE = MergeTree
ORDER BY username
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
