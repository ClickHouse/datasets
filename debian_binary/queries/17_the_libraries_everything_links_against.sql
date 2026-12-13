-- The shared libraries the most binaries link against. Counted from DT_NEEDED over every x86-64
-- ELF program and library in the archive, with how many packages ship a binary that needs it.
--
-- The dependency graph of a distribution, read off the binaries rather than the package
-- metadata: Depends says what a package needs installed, DT_NEEDED says which of the files the
-- dynamic linker will actually load. libc is in nearly everything; libstdc++ and libgcc_s are
-- the C++ runtime, and libm is close behind them; after the dynamic linker itself come the big
-- stacks - GLib, Qt, zlib, X11.
SELECT
    lib,
    count() AS binaries,
    uniqExact(f.package) AS packages
FROM
(
    SELECT sha256, arrayJoin(needed) AS lib
    FROM debian_binary_elf
    WHERE machine = 'X86_64'
) AS e
INNER JOIN
(
    SELECT DISTINCT sha256, package FROM debian_binary_files
    WHERE member = 'data' AND type = 'file' AND startsWith(head, '\x7fELF')
) AS f USING (sha256)
GROUP BY lib
ORDER BY binaries DESC
LIMIT 1000;
