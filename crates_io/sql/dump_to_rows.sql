-- Turn crates.io's database dump into one row per crate, at its newest non-yanked version.
--
-- Run by clickhouse-local against the extracted CSVs; __DATA__ is the directory they are in.
--
-- It lives under sql/ rather than beside the table definitions because `create_tables` globs
-- `<dataset>/*.sql` and runs every one of them as an ATTACH TABLE. Left in the dataset root,
-- this file gets sent to the server as a table definition, which fails in a confusing way:
-- "creating dump_to_rows if not exists", then a complaint about /var/lib/clickhouse/user_files.
--
-- WHICH VERSION IS "NEWEST" IS A SEMVER QUESTION, NOT A DATE QUESTION. A patch release to an
-- old branch can be published after a new major, so ordering by created_at picks the wrong one.
-- This orders by (major, minor, patch), then prefers a release over a prerelease of the same
-- core - 1.0.0 outranks 1.0.0-rc.2, which is what semver says and what Cargo does - and only
-- then falls back to the publication date.
--
-- Yanked versions are excluded. A yanked release stays downloadable so existing lockfiles keep
-- working, but Cargo will not choose it for a new dependency, so it is not what the ecosystem
-- means by the current version. How many a crate has is kept as a column instead.
WITH versions AS (
    SELECT
        crate_id,
        num,
        splitByChar('+', num)[1] AS no_build,
        position(no_build, '-') AS dash,
        if(dash > 0, substring(no_build, 1, dash - 1), no_build) AS core,
        if(dash > 0, substring(no_build, dash + 1), '') AS prerelease,
        splitByChar('.', core) AS part,
        toUInt32OrZero(part[1]) AS major,
        toUInt32OrZero(arrayElement(part, 2)) AS minor,
        toUInt32OrZero(arrayElement(part, 3)) AS patch,
        yanked = 't' AS is_yanked,
        toDateTime(created_at) AS version_created_at,
        ifNull(downloads, 0) AS version_downloads,
        ifNull(crate_size, 0) AS crate_size,
        license, edition, rust_version, keywords, categories
    FROM file('__DATA__/versions.csv', CSVWithNames)
),
newest AS (
    SELECT
        crate_id,
        argMax(num, key) AS version,
        argMax(version_created_at, key) AS version_created_at,
        argMax(version_downloads, key) AS version_downloads,
        argMax(crate_size, key) AS crate_size,
        argMax(license, key) AS license,
        argMax(edition, key) AS edition,
        argMax(rust_version, key) AS rust_version,
        argMax(ifNull(keywords, '{}'), key) AS keywords,
        argMax(ifNull(categories, '{}'), key) AS categories
    FROM (SELECT *, (major, minor, patch, empty(prerelease), version_created_at) AS key
          FROM versions WHERE NOT is_yanked)
    GROUP BY crate_id
),
counts AS (
    SELECT crate_id, count() AS total_versions, countIf(is_yanked) AS yanked_versions
    FROM versions GROUP BY crate_id
)
SELECT
    c.name AS name,
    n.version AS version,
    ifNull(c.description, '') AS description,
    ifNull(c.homepage, '') AS homepage,
    ifNull(c.repository, '') AS repository,
    ifNull(c.documentation, '') AS documentation,
    ifNull(n.license, '') AS license,
    -- PostgreSQL array literals: {a,b,c}. crates.io restricts keywords and categories to
    -- characters that never need quoting, so a plain split is safe here.
    arrayFilter(x -> x != '', splitByChar(',', replaceRegexpAll(n.keywords, '^\{|\}$', ''))) AS keywords,
    arrayFilter(x -> x != '', splitByChar(',', replaceRegexpAll(n.categories, '^\{|\}$', ''))) AS categories,
    ifNull(toString(n.rust_version), '') AS rust_version,
    -- CSV inference makes `edition` a number (2021), and NULL where a crate predates it.
    ifNull(toString(n.edition), '') AS edition,
    toDateTime(c.created_at) AS created_at,
    n.version_created_at AS version_created_at,
    toDateTime(c.updated_at) AS updated_at,
    ifNull(d.downloads, 0) AS downloads,
    n.version_downloads AS version_downloads,
    k.total_versions AS total_versions,
    k.yanked_versions AS yanked_versions,
    n.crate_size AS crate_size,
    0 AS files, 0 AS text_files, 0 AS lines, 0 AS bytes
FROM file('__DATA__/crates.csv', CSVWithNames) AS c
INNER JOIN newest AS n ON n.crate_id = c.id
INNER JOIN counts AS k ON k.crate_id = c.id
LEFT JOIN (SELECT crate_id, downloads FROM file('__DATA__/crate_downloads.csv', CSVWithNames)) AS d
       ON d.crate_id = c.id
ORDER BY name
FORMAT JSONEachRow
