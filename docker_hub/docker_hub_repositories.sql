-- Snapshots of Docker Hub repositories, one row per (repository, time read), from Docker Hub's
-- per-namespace repository listing: exact pull counts, stars, storage size, registration date.
--
-- Each namespace is read again about once a month, so a repository's rows are a time series of
-- its pull count. The namespaces come from those seen in the live feed (docker_hub_updates) and
-- from the namespaces of docker_hub_2020. Anonymous listing stops at the 100th repository of a
-- namespace ("pagination offset too large for anonymous requests"), so a namespace with more is
-- read twice - its 100 most pulled and its 100 most recently pushed - and `listing_truncated`
-- marks those rows: the namespace's other repositories are not here.
ATTACH TABLE datasets.docker_hub_repositories UUID '9b6af2cd-f790-58b2-9231-5d78506700d7'
(
    repo String COMMENT 'namespace/name',
    fetched_at DateTime('UTC'),
    namespace LowCardinality(String),
    repository_type LowCardinality(String),
    status Int16,
    status_description LowCardinality(String),
    description String,
    is_private Bool,
    star_count UInt32,
    pull_count UInt64,
    last_updated Nullable(DateTime64(6, 'UTC')) COMMENT 'last push',
    last_modified Nullable(DateTime64(6, 'UTC')) COMMENT 'last change to the repository''s settings or description',
    date_registered Nullable(DateTime64(6, 'UTC')),
    affiliation LowCardinality(String),
    media_types Array(LowCardinality(String)),
    content_types Array(LowCardinality(String)),
    categories Array(LowCardinality(String)) COMMENT 'category slugs',
    storage_size UInt64 COMMENT 'bytes Docker Hub stores for the repository, every tag included',
    source Nullable(String),
    listing_truncated Bool COMMENT 'the namespace has more repositories than an anonymous listing reaches'
)
ENGINE = ReplacingMergeTree
ORDER BY (repo, fetched_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
