-- Every repository's counters, sampled every time Repology updated it since 2016: 6.57 million
-- rows, which is how a distribution's growth and decay is visible rather than inferred.
--
-- The sampling interval is whatever the update cycle was at the time - roughly hourly now,
-- further apart in the early years - so take a daily maximum or an `argMax` per day rather
-- than counting rows.
--
-- The columns were added over the years and the early rows are NULL for the later ones.
-- `num_projects` and `num_maintainers` go back furthest.
--
-- `num_projects_comparable` is again the denominator that makes a freshness ratio honest; see
-- the note in `repology_repositories`.
ATTACH TABLE datasets.repology_repository_history UUID '65903a50-679e-5918-a9be-b6ecc0d9fbef'
(
    repo LowCardinality(String),
    ts DateTime('UTC'),
    num_projects Nullable(UInt32),
    num_projects_unique Nullable(UInt32),
    num_projects_newest Nullable(UInt32),
    num_projects_outdated Nullable(UInt32),
    num_projects_comparable Nullable(UInt32) COMMENT 'Projects whose version could be compared at all',
    num_projects_problematic Nullable(UInt32),
    num_projects_vulnerable Nullable(UInt32),
    num_problems Nullable(UInt32),
    num_maintainers Nullable(UInt32)
)
ENGINE = MergeTree
ORDER BY (repo, ts)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
