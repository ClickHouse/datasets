-- Every download of a file from PyPI, one row per download: `pip install requests` on a laptop, a CI
-- job, a mirror syncing - anything that fetched a distribution file through PyPI's CDN. ClickPy's
-- `pypi.pypi`, copied in full.
--
-- PyPI's linehaul parses the Fastly logs into BigQuery (bigquery-public-data.pypi.file_downloads),
-- and ClickPy narrows each day of it to these columns. The client IP is not in it, only the
-- country PyPI resolved it to. python_minor is the first two components of the Python version the
-- installer reported (empty when it reported none); installer and system are what the user agent
-- said, so they cover pip, uv, poetry, bandersnatch, browsers and anything else that asks.
--
-- libc, ci and filename start on 2026-01-08, when ClickPy began carrying them; earlier rows have
-- empty strings there and ci = 'unknown'. ci is linehaul's guess from the CI environment
-- variables an installer passes on, not a fact about the machine.
--
-- Ordered by project and then date, so one project's history is a contiguous range. A day across
-- all projects is not: for that, the clickpy_pypi_downloads_per_day* tables are far cheaper.
ATTACH TABLE datasets.clickpy_pypi UUID '839e080e-7e83-5925-a710-8082cc600584'
(
    date Date,
    country_code LowCardinality(String),
    project String,
    type LowCardinality(String),
    installer LowCardinality(String),
    python_minor LowCardinality(String),
    system LowCardinality(String),
    version String,
    libc Tuple(lib LowCardinality(String), version LowCardinality(String)),
    ci Enum8('false' = 0, 'true' = 1, 'unknown' = 2),
    filename String
)
ENGINE = MergeTree
ORDER BY (project, date, version, country_code, python_minor, system)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
