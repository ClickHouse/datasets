-- Every push to a public Docker Hub repository, as Docker Hub's own "recently updated" search
-- shows it: one row per (repository, update time), collected live since 2026-12-05.
--
-- The collector polls the catalog search sorted by update time about once a minute. Docker Hub
-- shows an anonymous client the 200 most recently updated repositories, about two and a half
-- minutes of pushes, so a poll a minute sees all of them; docker_hub_collector.feed_gap_seconds
-- records any stretch it could not see. A repository pushed twice between polls appears once, at
-- its later time. The other columns are what the search result says at that moment - free with
-- the poll, so every update carries a snapshot of the repository's stars and pull bucket.
ATTACH TABLE datasets.docker_hub_updates UUID '945a0044-086e-580a-ada7-a8d2de2bdcea'
(
    repo String COMMENT 'namespace/name; official images are library/<name>',
    updated_at DateTime64(6, 'UTC') COMMENT 'Docker Hub''s update time: the last push',
    observed_at DateTime('UTC') COMMENT 'when the collector saw it',
    created_at Nullable(DateTime64(6, 'UTC')),
    publisher LowCardinality(String),
    type LowCardinality(String) COMMENT 'image, plugin, ...',
    source LowCardinality(String) COMMENT 'community, verified_publisher, store, dhi, ...',
    short_description String,
    star_count UInt32,
    pull_count_bucket LowCardinality(String) COMMENT 'search rounds pull counts: 10K+, 5M+, ...; exact counts are in docker_hub_repositories',
    is_official Bool,
    is_automated Bool,
    archived Bool,
    last_pulled_at Nullable(DateTime64(6, 'UTC')),
    operating_systems Array(LowCardinality(String)),
    architectures Array(LowCardinality(String))
)
ENGINE = ReplacingMergeTree
ORDER BY (repo, updated_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
