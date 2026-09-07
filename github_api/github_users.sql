-- Daily snapshots of GitHub user profiles (followers, repos, company, location, ...) for users active the day before.
ATTACH TABLE datasets.github_users UUID '28a03fc7-1657-5f19-86fc-97845360b76f'
(
    time DateTime DEFAULT now(),
    id UInt64,
    login String,
    type LowCardinality(String),
    site_admin Bool,
    name String,
    company String,
    blog String,
    location String,
    email String,
    hireable Bool,
    bio String,
    twitter_username String,
    public_repos Int64,
    public_gists Int64,
    followers Int64,
    following Int64,
    created_at DateTime,
    updated_at DateTime
)
ENGINE = MergeTree
ORDER BY (login, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
