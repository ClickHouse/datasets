-- One row per PyPI project that has a source distribution, with every sdist it has ever had.
--
-- Run against `bigquery-public-data.pypi.distribution_metadata`, which PyPI maintains: one row
-- per distribution FILE, 26.4 million of them, 175.8 GiB. Only the small columns are selected,
-- so the query scans about 2 GiB rather than the whole table - `description` alone is most of
-- that 175.8 GiB, being every project's README.
--
-- Why BigQuery rather than pypi.org: the alternative is one request per project to the simple
-- API to find out what files it has, which is 1,015,807 requests a week against a nonprofit's
-- CDN to learn something PyPI already publishes in bulk. The project NAMES are still
-- cross-checked against https://pypi.org/simple/ so that a stale export cannot quietly shrink
-- the dataset.
--
-- `packagetype = 'sdist'` rather than a filename pattern: a .zip can be a wheel, and an sdist
-- can be a .tar.bz2. PyPI records what the file is, so use that.
--
-- Every version is returned, not the newest, because "newest" is PEP 440 ordering and BigQuery
-- cannot do it - 1.10 above 1.9, 2.0rc1 below 2.0, 1.0.post1 above 1.0. That comparison happens
-- in Python, in parse_index.py, over the 10.2 million rows this returns.
-- `__BUCKET__` of `__BUCKETS__` is substituted by lib.sh. The export is split because
-- `bq query` holds EVERY row in memory before it emits any: 10.2 million rows reached 5.4 GB
-- of RSS at 34 minutes with the output file still empty, and a failure at that point wastes
-- the whole run. Eight buckets means a bounded worker, partial progress kept on disk, and a
-- rerun that resumes. Each bucket scans the same ~2 GiB, so the cost goes from about a cent
-- to about eight - which, monthly, is not a consideration.
SELECT name, version, filename, path, size, UNIX_SECONDS(upload_time) AS upload_time,
       requires_python, license, summary, home_page, author
FROM `bigquery-public-data.pypi.distribution_metadata`
WHERE packagetype = 'sdist'
  AND MOD(ABS(FARM_FINGERPRINT(name)), __BUCKETS__) = __BUCKET__
