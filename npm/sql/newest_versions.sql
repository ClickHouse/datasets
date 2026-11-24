-- One row per npm package version, from deps.dev's weekly snapshot of the registry.
--
-- `__BUCKET__` of `__BUCKETS__` and `__SNAPSHOT__` are substituted by lib.sh.
--
-- THE `>` FILTER IS NOT OPTIONAL. deps.dev stores synthetic dependency-graph nodes in the
-- same `Name` column as real packages, spelled like
-- `@-xun/symbiote>3.2.0>mdast-util-tight-comments>micromark-util-symbol`. There are 8,769,838
-- of them against 4,602,823 real names. Without the filter the loader would spend days
-- fetching package names that have never existed and record every one as "not downloadable",
-- which is a silently partial dataset rather than an error.
--
-- 4,602,823 is 0.8% off `replicate.npmjs.com/registry/_all_docs`'s `total_rows` of 4,638,875,
-- and lib.sh checks the two against each other for exactly that reason.
--
-- `VersionInfo.Ordinal` is deps.dev's own version ordering. It saves implementing semver
-- precedence, including the prerelease rules that make `1.0.0-rc.1` sort below `1.0.0`.
--
-- Partition pruning must be a BETWEEN range on `SnapshotAt`. An equality against the exact
-- snapshot timestamp dry-runs as 0 bytes and does not prune; querying the
-- `PackageVersionsLatest` view dry-runs at 701 GB because its own filter cannot be pruned
-- statically. This form prices at about 5 GB for all of npm.
SELECT Name AS name,
       Version AS version,
       VersionInfo.Ordinal AS ordinal,
       VersionInfo.IsRelease AS is_release,
       -- Licenses is mode=REPEATED - an ARRAY<STRING> - and `bq --format=csv` cannot render
       -- an array. It runs the whole query first and only then fails at output time, so a
       -- six-minute export dies with no useful message and a dry run never catches it,
       -- because a dry run validates SQL and not rendering. Flatten it here.
       ARRAY_TO_STRING(Licenses, ' OR ') AS licenses,
       Description AS description,
       Deprecated AS deprecated,
       UNIX_SECONDS(UpstreamPublishedAt) AS published_at
FROM `bigquery-public-data.deps_dev_v1.PackageVersions`
WHERE SnapshotAt BETWEEN TIMESTAMP('__SNAPSHOT__') AND TIMESTAMP_ADD(TIMESTAMP('__SNAPSHOT__'), INTERVAL 1 DAY)
  AND System = 'NPM'
  AND NOT CONTAINS_SUBSTR(Name, '>')
  AND MOD(ABS(FARM_FINGERPRINT(Name)), __BUCKETS__) = __BUCKET__
