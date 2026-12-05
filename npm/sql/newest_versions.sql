-- One row per npm package version, from deps.dev's weekly snapshot of the registry.
--
-- `__SNAPSHOT__` is substituted by lib.sh. This is ClickHouse SQL, read through the bigquery()
-- table function with the Storage Read API; it used to be GoogleSQL run by the `bq` CLI and
-- split into buckets, because `bq query` holds every row in memory before emitting any. The
-- Storage Read API streams, so there is one query and no buckets: 79,115,363 rows in 6.53 s,
-- against 6,906 rows/s through `bq query`.
--
-- THE `>` FILTER IS NOT OPTIONAL. deps.dev stores synthetic dependency-graph nodes in the
-- same `Name` column as real packages, spelled like
-- `@-xun/symbiote>3.2.0>mdast-util-tight-comments>micromark-util-symbol`. There are 8,769,838
-- of them against 4,602,823 real names. Without the filter the loader would spend days
-- fetching package names that have never existed and record every one as "not downloadable",
-- which is a silently partial dataset rather than an error.
--
-- `VersionInfo.Ordinal` is deps.dev's own version ordering. It saves implementing semver
-- precedence, including the prerelease rules that make `1.0.0-rc.1` sort below `1.0.0`.
--
-- `is_release` IS A STRING, deliberately. parse_index.py decides what is a prerelease with
-- `str(row.get("is_release")).lower() == "true"`, which is what bq's CSV gave it. ClickHouse
-- renders a Bool as 1 or 0, so emitting the bool itself would make every version a prerelease
-- and silently change which version of each package the loader fetches.
--
-- Everything is non-NULL by construction: ClickHouse writes \N for a NULL in CSV and the
-- Python reader would take that as the literal text.
--
-- The day is a half-open range rather than an equality. The snapshot's stored value carries
-- microseconds (2026-11-30 21:00:59.457086) which the `bq` CLI displays truncated, and an
-- equality on the displayed value matches nothing - through the Storage Read API that is an
-- empty stream rather than an error.
SELECT Name AS name,
       Version AS version,
       ifNull(VersionInfo.Ordinal, 0) AS ordinal,
       if(ifNull(VersionInfo.IsRelease, false), 'true', 'false') AS is_release,
       arrayStringConcat(Licenses, ' OR ') AS licenses,
       ifNull(Description, '') AS description,
       ifNull(Deprecated, '') AS deprecated,
       ifNull(toUnixTimestamp(UpstreamPublishedAt), 0) AS published_at
FROM bigquery(__COLLECTION__, dataset='deps_dev_v1', table='PackageVersions')
WHERE SnapshotAt >= toDateTime64('__SNAPSHOT__ 00:00:00', 6)
  AND SnapshotAt <  toDateTime64('__SNAPSHOT__ 00:00:00', 6) + INTERVAL 1 DAY
  AND System = 'NPM'
  AND position(Name, '>') = 0
