-- The git repositories behind the images: 378,615 GitHub and Bitbucket repositories that
-- docker_hub_2020_images.source_repo_id points at (the `repository` table of the ICSME 2020 dump;
-- CC BY 4.0). The GitHub fields are the GitHub API's repository object as the miner read it;
-- Bitbucket repositories have only the fields Bitbucket's API has, and NULL elsewhere.
ATTACH TABLE datasets.docker_hub_2020_repositories UUID '9b1fea42-12e4-597e-b6cb-cf0c005f4bad'
(
    repo_id UInt32 COMMENT 'the data set''s own id; the key',
    repo_name String COMMENT 'owner/name as the image linked it',
    full_name Nullable(String) COMMENT 'owner/name as the API returned it',
    repo_location LowCardinality(String) COMMENT 'GitHub or Bitbucket',
    owner Nullable(String),
    owner_id Nullable(String),
    description Nullable(String),
    fork Nullable(Bool),
    branches Array(Tuple(name String, commit_sha String)) COMMENT 'every branch and its head commit; [] where NULL in the source',
    tags Array(Tuple(name String, commit_sha String)) COMMENT 'every git tag and its commit',
    releases Nullable(String) COMMENT 'JSON array of the GitHub release objects',
    languages Map(String, UInt64) COMMENT 'bytes of code per language, as GitHub counts them',
    language LowCardinality(Nullable(String)) COMMENT 'GitHub''s predominant language',
    created_at Nullable(DateTime('UTC')),
    updated_at Nullable(DateTime('UTC')),
    pushed_at Nullable(DateTime('UTC')),
    homepage Nullable(String),
    size Nullable(UInt32) COMMENT 'kilobytes',
    commits_count Nullable(UInt32),
    commits Array(UInt32) COMMENT 'ids of its rows in docker_hub_2020_commits',
    stargazers_count Nullable(UInt32),
    watchers_count Nullable(UInt32),
    has_issues Nullable(Bool),
    has_projects Nullable(Bool),
    has_downloads Nullable(Bool),
    has_wiki Nullable(Bool),
    has_pages Nullable(Bool),
    forks_count Nullable(UInt32),
    archived Nullable(Bool),
    disabled Nullable(Bool),
    open_issues_count Nullable(UInt32),
    license LowCardinality(Nullable(String)),
    forks Nullable(UInt32),
    open_issues Nullable(UInt32),
    watchers Nullable(UInt32),
    default_branch Nullable(String),
    network_count Nullable(UInt32),
    subscribers_count Nullable(UInt32)
)
ENGINE = MergeTree
ORDER BY repo_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
