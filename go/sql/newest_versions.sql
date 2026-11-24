-- One row per Go module version, from deps.dev's weekly snapshot.
--
-- `__BUCKET__` of `__BUCKETS__` and `__SNAPSHOT__` are substituted by lib.sh.
--
-- Go has no registry in the usual sense. A module is a VCS repository at a tag, and
-- proxy.golang.org is a caching mirror of all of them, so there is no index to download -
-- only `index.golang.org/index`, a cursor-walked feed that takes about 31,600 sequential
-- requests to replay. deps.dev has already done that walk, which is why the index comes from
-- here instead.
--
-- `VersionInfo.Ordinal` is deps.dev's version ordering. For Go that matters more than
-- elsewhere, because alongside semver tags Go has PSEUDO-VERSIONS -
-- `v0.0.0-20190404164418-38d8ce5564a5` - which encode a commit date and hash for a module
-- that has never been tagged. They sort below any real release of the same major version,
-- and reimplementing that is not worth doing twice.
--
-- The synthetic-graph-node filter that npm needs is applied here too, cheaply, because the
-- same column holds them for every system deps.dev tracks.
--
-- Partition pruning must be a BETWEEN range on `SnapshotAt`; an equality against the exact
-- snapshot timestamp does not prune, and the `PackageVersionsLatest` view cannot be pruned
-- at all.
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
  AND System = 'GO'
  AND NOT CONTAINS_SUBSTR(Name, '>')
  AND MOD(ABS(FARM_FINGERPRINT(Name)), __BUCKETS__) = __BUCKET__
