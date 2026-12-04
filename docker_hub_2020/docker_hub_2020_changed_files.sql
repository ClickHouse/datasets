-- The files each commit in docker_hub_2020_commits changed: 124,192,028 rows (the `changedfile`
-- table of the ICSME 2020 dump; CC BY 4.0). The miner kept the patch only for Dockerfiles, so
-- `patch` is NULL on 122,174,900 rows.
ATTACH TABLE datasets.docker_hub_2020_changed_files UUID '5132c063-90d5-5693-b50e-04979cb3616f'
(
    changedfile_id UInt32 COMMENT 'the data set''s own row id; docker_hub_2020_commits.changed_files lists them',
    repo_id UInt32 COMMENT 'docker_hub_2020_repositories.repo_id',
    commit_sha String COMMENT 'docker_hub_2020_commits.commit_sha',
    filename String COMMENT 'path of the file in the repository',
    status LowCardinality(String) COMMENT 'added, modified, removed, renamed',
    additions_count UInt32,
    deletions_count UInt32,
    changes_count UInt32,
    patch Nullable(String) COMMENT 'Dockerfiles only'
)
ENGINE = MergeTree
ORDER BY (repo_id, commit_sha, changedfile_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
