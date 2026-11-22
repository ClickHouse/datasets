-- Every line of every text file of every crate on crates.io, at its newest version. One row
-- per line.
--
-- Rust, and the things Rust packages carry: build scripts, generated bindings, the `Cargo.toml`
-- that declares each crate's dependencies, and a great deal of C - `-sys` crates vendor the
-- library they bind, so a surprising share of crates.io is somebody else's C.
--
-- `line` is what was between the terminators: no trimming, no tab expansion, CRLF normalised
-- away, 1-based numbering. An empty string is a blank line, not a missing value.
ATTACH TABLE datasets.crates_io_lines UUID '043c7510-d1e2-5d33-86c1-f16b60860daa'
(
    name String,
    version String,
    path String,
    line_number UInt32,
    line String
)
ENGINE = MergeTree
ORDER BY (name, path, line_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
