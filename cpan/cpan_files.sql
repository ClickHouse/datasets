-- Every file in every CPAN archive, including the ones that did not become lines.
--
-- The inventory; `cpan_lines` is the corpus. `skipped` says why a file has no lines - `binary`
-- (holds a NUL), `too_large` (over 1 MiB), `not_utf8` - and is empty for the ones that do.
--
-- CPAN is the one archive in this collection that is not all tar: 180 of its 44,619
-- distributions are zip files and nine are bzip2. The loader reads all of them, which is why
-- the shared extractor handles zip at all.
ATTACH TABLE datasets.cpan_files UUID '0b2336a2-48fa-5c2a-a58f-b66544fe0eae'
(
    distribution String,
    version String,
    path String,
    size UInt32,
    lines UInt32,
    language LowCardinality(String),
    skipped LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (distribution, version, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
