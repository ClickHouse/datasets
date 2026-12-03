-- The size of one function in every release that has it: `DB::executeQuery`, the entry point of
-- every query.
--
-- A symbol is matched by its mangled name, which is stable as long as the signature is; when
-- the signature changes, the mangled name does too, and the function appears to stop and a new
-- one to start - visible below as a change in `symbol`. The overload that reads a query from a
-- buffer is the one the server runs (the benchmark tools define others). Before 23.x only
-- exported symbols are known (the binary's .dynsym), which happens to include this one.
SELECT
    version,
    toString(arch) AS arch,
    size,
    symbol
FROM clickhouse_binary_symbols
INNER JOIN clickhouse_binary_versions USING (version_major, version_minor, version_patch, version_addendum, arch)
WHERE match(symbol, '^_ZN2DB12executeQueryE.*ReadBuffer') AND type IN ('FUNC', '')
  AND arch = 'amd64'
ORDER BY version_major, version_minor, version_patch, version_addendum, size DESC
LIMIT 1 BY version_major, version_minor, version_patch, version_addendum
LIMIT 200;
