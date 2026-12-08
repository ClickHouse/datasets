-- Public profiles of everyone who appears in the other tables - authors, commenters, reviewers,
-- reactors, editors, assignees - and of bots and organizations: name, company, location, bio,
-- public email, website, social accounts, follower counts, public organizations (in data).
-- Read again about weekly. One row per version of a profile (id, updated_at), so a changed
-- company or location keeps its history; the latest is argMax(..., updated_at).
-- A deleted account stops being read and keeps its last row.
ATTACH TABLE datasets.clickhouse_github_users UUID '05d96a2e-b59e-5324-a095-b04a059ce00c'
(
    id String,
    login LowCardinality(String),
    type LowCardinality(String) COMMENT 'User, Bot, Organization, Mannequin',
    name String,
    company String,
    location String,
    bio String,
    email String,
    website String,
    twitter String,
    avatar_url String,
    created_at Nullable(DateTime64(3, 'UTC')),
    updated_at DateTime64(3, 'UTC') COMMENT 'when the profile last changed',
    followers UInt32,
    following UInt32,
    public_repos UInt32,
    data JSON,
    observed_at DateTime64(3, 'UTC') COMMENT 'when the crawler read it; the version that wins in FINAL'
)
ENGINE = ReplacingMergeTree(observed_at)
ORDER BY (id, updated_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
