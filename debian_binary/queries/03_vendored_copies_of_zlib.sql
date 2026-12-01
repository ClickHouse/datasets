-- Which binaries carry their own copy of zlib, and which version. Debian policy says to link
-- the system library, so every hit here is a statically linked or bundled copy that a zlib
-- security update does not reach.
--
-- zlib compiles a copyright string into every build, `inflate 1.2.13 Copyright 1995-2022 Mark
-- Adler`, so the version can be read straight out of the machine code. That is the kind of
-- question this table exists for: a grep through the bytes of every executable in the
-- distribution, which is a scan of the content column and not a quick one.
-- Restricting to ELF files through `head` first keeps the bytes read to the binaries.
SELECT
    extract(content, 'inflate (\\d+\\.\\d+(?:\\.\\d+)*) Copyright') AS zlib_version,
    count() AS files,
    uniqExact(package) AS packages,
    groupUniqArray(10)(package) AS examples
FROM debian_binary_files
WHERE member = 'data' AND type = 'file' AND startsWith(head, '\x7fELF')
  AND position(content, 'inflate ') > 0
  AND zlib_version != ''
GROUP BY zlib_version
ORDER BY zlib_version;
