-- The compilers that built Debian, from the .comment section. Every object carries one string per
-- compiler or linker that touched it, so an object linked from GCC- and Clang-built code lists
-- both.
--
-- The version numbers are the toolchain each package was last rebuilt with, so they are also a
-- picture of how stale the archive is: unstable rebuilds a package when it changes, not when
-- the compiler does. Normalised to family and major version.
SELECT
    multiIf(c LIKE 'GCC: %', 'GCC',
            c ILIKE '%clang version%', 'Clang',
            c LIKE 'rustc version%', 'rustc',
            c LIKE 'Linker: %', 'linker',
            c LIKE 'GHC %', 'GHC',
            'other') AS family,
    multiIf(family = 'GCC', extract(c, '\\) (\\d+)\\.'),
            family = 'Clang', extract(c, 'clang version (\\d+)'),
            family = 'rustc', extract(c, 'rustc version (\\d+\\.\\d+)'),
            family = 'linker', extract(c, 'Linker: (.*?) \\d'),
            family = 'GHC', extract(c, 'GHC (\\d+\\.\\d+)'),
            '') AS version,
    count() AS objects,
    any(c) AS example
FROM debian_binary_elf
ARRAY JOIN comment AS c
GROUP BY family, version
ORDER BY objects DESC
LIMIT 1000;
