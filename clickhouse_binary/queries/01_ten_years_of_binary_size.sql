-- How big the ClickHouse binary has been, release by release, since 2017.
--
-- The last patch release of every minor version, amd64: the file size, how much of it is machine
-- code, and how many symbols it names. The code grows about tenfold over the period, from 45 MiB
-- in 1.1.54318 to over 500 MiB; the rest of the file is read-only data, unwind tables and the
-- symbol table. `symbols` jumps at 23.x, which is not the code doubling: it is the binary starting
-- to ship its full `.symtab` rather than only the exported `.dynsym` (see `symbol_source`).
-- `.text` is read from the section table, so this touches clickhouse_binary_versions only and
-- returns at once.
SELECT
    version,
    toDate(mtime) AS built,
    formatReadableSize(file_size) AS file,
    formatReadableSize(arraySum((n, s) -> if(startsWith(n, '.text'), s, 0), sections.name, sections.size)) AS code,
    symbols,
    symbol_source
FROM clickhouse_binary_versions
WHERE arch = 'amd64'
  AND (version_major, version_minor, version_patch, version_addendum) IN (
      SELECT version_major, version_minor, max((version_patch, version_addendum)).1, max((version_patch, version_addendum)).2
      FROM clickhouse_binary_versions WHERE arch = 'amd64' GROUP BY version_major, version_minor)
ORDER BY version_major, version_minor;
