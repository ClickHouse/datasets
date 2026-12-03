-- One row per PyPI project that ships source, at the version pip would install.
--
-- 1,015,807 of PyPI's 947,105+ project names have a source distribution. The rest are
-- wheels-only: a wheel is a built artefact, and while it contains .py files for a pure-Python
-- project it contains compiled objects for anything else, and it is not what the author wrote.
-- A project with no sdist has no source to read and is absent here.
--
-- `version` is chosen by PEP 440, which is neither semver nor a tuple of integers: 1.10 is
-- above 1.9, 2.0rc1 is below 2.0, 1.0.post1 is above 1.0, and an epoch like 1!1.0 beats
-- everything. Pre-releases are excluded unless a project has nothing else, because `pip
-- install foo` would not give you 2.0rc1 while 1.9 exists.
--
-- `license` is the declared string and it is a mess by nature: PyPI's metadata lets it be an
-- SPDX identifier, a license name, or the entire text of the license pasted into the field.
-- It is truncated at 200 characters. `classifiers` would be the structured answer and is not
-- carried here; the BigQuery table has it if it is ever wanted.
--
-- `size` is the sdist's own compressed size, from PyPI's metadata, not the sum of the files
-- inside it - that is `bytes`.
ATTACH TABLE datasets.pypi_projects UUID '610d550c-1beb-5614-8efb-f9d5ce952aab'
(
    name String,
    version String,
    total_versions UInt32,
    filename String,
    size UInt32,
    upload_time DateTime,
    requires_python String,
    license String,
    summary String,
    home_page String,
    author String,
    files UInt32,
    text_files UInt32,
    lines UInt64,
    bytes UInt64
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
