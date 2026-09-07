-- Daily snapshots of GitHub repository metadata (stars, forks, language, topics, ...) for every repository
-- that received a star the day before, fetched from the GitHub REST API.
ATTACH TABLE datasets.github_repos UUID '294392eb-5dc1-5a99-b081-c4c169aaf720'
(
    time DateTime DEFAULT now(),
    id UInt64,
    full_name String,
    owner_id UInt64,
    owner_type LowCardinality(String),
    description String,
    fork Bool,
    created_at DateTime,
    updated_at DateTime,
    pushed_at DateTime,
    homepage String,
    size UInt64,
    stargazers_count UInt32,
    forks_count UInt32,
    subscribers_count UInt32,
    language LowCardinality(String),
    has_issues Bool,
    has_projects Bool,
    has_downloads Bool,
    has_wiki Bool,
    has_pages Bool,
    archived Bool,
    disabled Bool,
    is_template Bool,
    allow_forking Bool,
    open_issues_count UInt32,
    license_key LowCardinality(String),
    topics Array(LowCardinality(String)),
    default_branch LowCardinality(String),
    parent_id UInt64,
    parent_full_name String
)
ENGINE = MergeTree
ORDER BY (full_name, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
