-- The C underneath Rust.
--
-- A `-sys` crate is the convention for a thin binding to a system library: it carries a
-- `build.rs` that locates or compiles the C, and exposes the raw symbols for a safe wrapper
-- to sit on top of. Finding them is the clearest way to see what Rust actually depends on
-- that is not Rust.
--
-- `build.rs` on its own is broader - any crate that needs to run code at build time has one,
-- including those generating bindings with bindgen or compiling vendored C with the `cc`
-- crate. Both are counted, with the C and C++ they carry.
SELECT kind,
       count() AS crates,
       formatReadableQuantity(sum(c.downloads)) AS downloads,
       formatReadableQuantity(sum(c.lines)) AS total_lines,
       formatReadableQuantity(sum(native.c_lines)) AS c_and_cpp_lines
FROM crates_io_crates AS c
LEFT JOIN
(
    SELECT name,
           maxIf(1, path = 'build.rs') AS has_build_rs,
           sumIf(lines, language IN ('C', 'C++')) AS c_lines
    FROM crates_io_files
    GROUP BY name
    SETTINGS max_bytes_before_external_group_by = 4000000000
) AS native ON native.name = c.name
GROUP BY multiIf(endsWith(c.name, '-sys'), 'a -sys binding crate',
                 native.has_build_rs > 0 AND native.c_lines > 0, 'build.rs, and ships C',
                 native.has_build_rs > 0, 'build.rs, no C of its own',
                 native.c_lines > 0, 'ships C without a build.rs',
                 'pure Rust') AS kind
ORDER BY crates DESC;
