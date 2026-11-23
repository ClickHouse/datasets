-- Every file in every Haskell package, including the ones that did not become lines.
--
-- The inventory; `hackage_lines` is the corpus. `skipped` says why a file has no lines -
-- `binary` (holds a NUL), `too_large` (over 1 MiB), `not_utf8`.
--
-- Paths have the `<name>-<version>/` wrapper stripped, so `src/Foo.hs` is `src/Foo.hs`.
--
-- `language` separates the Haskell family rather than lumping it: `.hsc` and `.chs` are
-- Haskell with C bindings woven in for hsc2hs and c2hs to expand, and `.hs-boot` is a
-- hand-written interface that breaks a module cycle, so all three read as Haskell. `.lhs` is
-- Literate Haskell and is listed apart, because it is a document with code indented into it
-- and most of its lines are prose.
ATTACH TABLE datasets.hackage_files UUID '27934ee3-2c8b-5ff7-aaf9-3725b210479b'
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
