-- Every file in every gem, including the ones that did not become lines.
--
-- The inventory; `rubygems_lines` is the corpus. `skipped` says why a file has no lines -
-- `binary` (holds a NUL), `too_large` (over 1 MiB), `not_utf8`.
--
-- Paths are as the gem unpacks: flat, `lib/foo.rb` at the top, no wrapping directory. That is
-- unlike every other archive in this collection and is a property of the format - the source
-- lives in a data.tar.gz inside the .gem, and that inner tar has no wrapper.
ATTACH TABLE datasets.rubygems_files UUID 'a10d442a-f00d-5bed-a665-7c66af3005be'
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
