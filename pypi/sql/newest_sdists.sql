-- One row per PyPI source distribution, from BigQuery's own PyPI metadata table.
--
-- `__COLLECTION__` is substituted by lib.sh. This is ClickHouse SQL, read through the bigquery()
-- table function with the Storage Read API; it used to be GoogleSQL run by the `bq` CLI and split
-- into buckets, because `bq query` holds every row in memory before emitting any and this table
-- paged out at roughly 5,000 rows a second. The Storage Read API streams, so there is one query
-- and no buckets.
--
-- Not deps.dev: `bigquery-public-data.pypi.distribution_metadata` is PyPI's own file-level
-- metadata, which is what carries the `path` of each artefact. It has no snapshot column, so
-- there is no date restriction here - the whole table is the current state.
--
-- Everything is non-NULL by construction: ClickHouse writes \N for a NULL in CSV and
-- parse_index.py would take that as the literal text.
SELECT ifNull(name, '') AS name,
       ifNull(version, '') AS version,
       ifNull(filename, '') AS filename,
       ifNull(path, '') AS path,
       ifNull(size, 0) AS size,
       ifNull(toUnixTimestamp(upload_time), 0) AS upload_time,
       ifNull(requires_python, '') AS requires_python,
       ifNull(license, '') AS license,
       ifNull(summary, '') AS summary,
       ifNull(home_page, '') AS home_page,
       ifNull(author, '') AS author
FROM bigquery(__COLLECTION__, dataset='pypi', table='distribution_metadata')
WHERE packagetype = 'sdist'
