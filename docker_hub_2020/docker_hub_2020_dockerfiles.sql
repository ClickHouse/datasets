-- Every version of every Dockerfile in the git repositories behind the images: 1,920,195 rows, one
-- per (Dockerfile, commit that changed it) - the `dockerfile` table of the ICSME 2020 dump
-- (CC BY 4.0). `content` is the whole file at that commit and `diff` the patch against its parent.
ATTACH TABLE datasets.docker_hub_2020_dockerfiles UUID '54455d24-90ef-5aaa-9c0a-855cb3e4dfd4'
(
    dockerfile_id UInt32,
    image_name String COMMENT 'docker_hub_2020_images.image_name',
    content String COMMENT 'the Dockerfile at this commit',
    filename String,
    path String COMMENT 'path of the Dockerfile inside the repository',
    repo_id UInt32 COMMENT 'docker_hub_2020_repositories.repo_id',
    repo_name String,
    repo_location LowCardinality(String) COMMENT 'GitHub or Bitbucket',
    commit_sha String,
    diff Nullable(String) COMMENT 'patch against the parent version',
    author_committed_at Nullable(DateTime('UTC')),
    committer_committed_at Nullable(DateTime('UTC')),
    message Nullable(String) COMMENT 'commit message'
)
ENGINE = MergeTree
ORDER BY (image_name, path, dockerfile_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
