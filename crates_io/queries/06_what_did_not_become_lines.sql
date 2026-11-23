-- The filter, measured.
--
-- A file becomes lines if it decodes as UTF-8, holds no NUL byte, and is under 1 MiB.
-- Everything that fails is still in `crates_io_files` with a reason, which is the only way to
-- know what a corpus of source code left out.
--
-- crates.io is tidier than most registries here, because `cargo package` includes what the
-- manifest says and nothing else by default. What does show up is vendored C, test fixtures,
-- and the occasional crate that ships a font or a dataset.
SELECT if(skipped = '', 'read into crates_io_lines', skipped) AS outcome,
       formatReadableQuantity(count()) AS files,
       round(100 * count() / sum(count()) OVER (), 2) AS pct_of_files,
       formatReadableSize(sum(size)) AS bytes,
       round(100 * sum(size) / sum(sum(size)) OVER (), 2) AS pct_of_bytes,
       uniqExact(name) AS crates
FROM crates_io_files
GROUP BY skipped
ORDER BY sum(size) DESC;
