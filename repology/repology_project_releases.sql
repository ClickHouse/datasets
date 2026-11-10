-- When each version of each project first appeared anywhere, and when it stopped being the
-- version anyone shipped: 24.9 million rows, the release history of free software as the
-- distributions saw it.
--
-- A row is one (project, version) pair. `start_ts` is the first time any repository was seen
-- carrying that version and `end_ts` the time the last one stopped - so the interval is the
-- version's life in the packaging world, not upstream's release-to-release gap, and it begins
-- when the first packager noticed rather than when the tarball went up.
--
-- `trusted_start_ts` is the same thing counted only from repositories Repology trusts to
-- report versions accurately. Where they differ, the earlier `start_ts` came from a source
-- that sometimes invents versions, and `trusted_start_ts` is the date to quote. A row whose
-- `end_ts` is NULL is a version somebody still ships.
--
-- History begins on 2020-02-13, when Repology started keeping this table, and a great many
-- rows carry exactly that date: they are versions that already existed when the recording
-- started. Anything in the first weeks is the date Repology began looking, not the date of
-- the release. `repology_repo_versions` has the same floor and the same caveat.
ATTACH TABLE datasets.repology_project_releases UUID '6ba81d98-8a38-57df-9155-427aab43e7dc'
(
    project String,
    version String COMMENT 'The normalised upstream version',
    start_ts Nullable(DateTime('UTC')) COMMENT 'First seen in any repository',
    trusted_start_ts Nullable(DateTime('UTC')) COMMENT 'First seen in a repository trusted on versions - the date to quote where it differs',
    end_ts Nullable(DateTime('UTC')) COMMENT 'When the last repository stopped carrying it; NULL while somebody still does'
)
ENGINE = MergeTree
ORDER BY (project, start_ts)
-- allow_nullable_key, because `start_ts` is in the sort key and PostgreSQL allows it to be
-- NULL. No row in any dump so far is, but the column is declared nullable upstream and the
-- alternative - a non-nullable column - turns a single odd row into a failed daily load.
-- A NULL sorts first within its project, which is where a release with no known start belongs.
SETTINGS disk = 'datasets', allow_nullable_key = 1, refresh_parts_interval = 3600;
