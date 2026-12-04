-- Every commit of the git repositories in docker_hub_2020_repositories: 23,376,349 commits (the
-- `commit` table of the ICSME 2020 dump; CC BY 4.0), not only those that touched a Dockerfile.
ATTACH TABLE datasets.docker_hub_2020_commits UUID '927517f1-ec76-5145-8c9f-2ea1a671d36d'
(
    commit_id UInt32 COMMENT 'the data set''s own row id; docker_hub_2020_repositories.commits lists them',
    commit_sha String,
    repo_id UInt32 COMMENT 'docker_hub_2020_repositories.repo_id',
    parents Array(String) COMMENT 'sha of each parent commit',
    message String,
    author_username Nullable(String) COMMENT 'GitHub login, where GitHub could tie the commit to an account',
    committer_username Nullable(String),
    author_id Nullable(String),
    committer_id Nullable(String),
    repo_name String,
    repo_location LowCardinality(String) COMMENT 'GitHub or Bitbucket',
    stats_total Nullable(UInt32) COMMENT 'lines changed',
    stats_additions Nullable(UInt32),
    stats_deletions Nullable(UInt32),
    changed_file_count Nullable(UInt32),
    changed_files Array(UInt32) COMMENT 'ids of its rows in docker_hub_2020_changed_files',
    author_committed_at DateTime('UTC'),
    committer_committed_at DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY (repo_id, committer_committed_at, commit_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
