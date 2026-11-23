-- Every file in every PyPI source distribution, including the ones that did not become lines.
--
-- The inventory; `pypi_lines` is the corpus. `skipped` says why a file has no lines -
-- `binary` (holds a NUL), `too_large` (over 1 MiB), `not_utf8`.
--
-- Paths have the `<name>-<version>/` wrapper stripped. An sdist is supposed to have exactly
-- one, and almost all do; the few that do not are left alone rather than gutted.
--
-- This is where PyPI's shape shows. An sdist is whatever `setup.py sdist` was told to include,
-- which for most projects is the package plus its tests, and for a stubborn minority is the
-- whole repository: CI configuration, documentation sources, vendored dependencies, and
-- sometimes a few hundred megabytes of model weights or reference data. The `skipped` column
-- is how to see that rather than guess at it.
ATTACH TABLE datasets.pypi_files UUID '221813de-71ad-5615-93b2-c33714a359ef'
(
    name String,
    version String,
    path String,
    size UInt32,
    lines UInt32,
    language LowCardinality(String),
    skipped LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (name, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
