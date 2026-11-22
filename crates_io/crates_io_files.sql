-- Every file in every `.crate` archive, including the ones that did not become lines.
--
-- The inventory; `crates_io_lines` is the corpus. `skipped` says why a file has no lines -
-- `binary` (holds a NUL), `too_large` (over 1 MiB), `not_utf8` - and is empty for the ones
-- that do.
--
-- A `.crate` is a gzipped tar that Cargo builds from the package directory, so it is already
-- filtered: Cargo excludes the target directory and anything .gitignore'd unless told
-- otherwise. That makes this the tidiest of the source corpora here - very little vendored
-- build output, and what binary content there is tends to be test fixtures.
ATTACH TABLE datasets.crates_io_files UUID '236a19ac-01fc-5170-97ff-a2282098faca'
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
