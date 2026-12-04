-- GitHub accounts that own the repositories in docker_hub_2020_repositories: 144,294 profiles as the
-- GitHub API returned them around May 2020 (the `githubuser` table of the ICSME 2020 dump;
-- CC BY 4.0). Every field is one the account holder made public on their profile.
ATTACH TABLE datasets.docker_hub_2020_github_users UUID 'b4809f5e-e06b-5425-a7cc-3731af05cdb8'
(
    username String COMMENT 'GitHub login; docker_hub_2020_repositories.owner',
    user_id String,
    user_type LowCardinality(String) COMMENT 'User or Organization',
    name Nullable(String),
    company Nullable(String),
    blog String,
    location Nullable(String),
    email Nullable(String) COMMENT 'the public profile email',
    hireable Nullable(String),
    bio Nullable(String),
    public_repos UInt32,
    public_gists UInt32,
    followers UInt32,
    following UInt32,
    created_at DateTime('UTC'),
    updated_at DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY username
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
