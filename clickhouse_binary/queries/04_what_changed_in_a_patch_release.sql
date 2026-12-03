-- What one patch release changed, function by function: the two newest releases of the newest
-- branch, compared through their symbol tables.
--
-- A patch release is a handful of backported fixes, and the symbol tables show where they
-- landed: functions that appeared, disappeared, or changed size. Everything else in the binary
-- moved - a function that grew by one byte shifts everything after it - which is why comparing
-- the bytes at equal offsets says almost nothing, and comparing symbols says a lot.
WITH releases AS (
    SELECT version_major, version_minor, version_patch, version_addendum
    FROM clickhouse_binary_versions
    WHERE arch = 'amd64' AND (version_major, version_minor) = (
        SELECT version_major, version_minor FROM clickhouse_binary_versions WHERE arch = 'amd64'
        ORDER BY version_major DESC, version_minor DESC LIMIT 1)
    ORDER BY version_patch DESC, version_addendum DESC LIMIT 2),
old AS (SELECT symbol, sum(size) AS size FROM clickhouse_binary_symbols
        WHERE arch = 'amd64' AND (version_major, version_minor, version_patch, version_addendum) IN (SELECT * FROM releases ORDER BY version_patch ASC, version_addendum ASC LIMIT 1)
        GROUP BY symbol),
new AS (SELECT symbol, sum(size) AS size FROM clickhouse_binary_symbols
        WHERE arch = 'amd64' AND (version_major, version_minor, version_patch, version_addendum) IN (SELECT * FROM releases ORDER BY version_patch DESC, version_addendum DESC LIMIT 1)
        GROUP BY symbol)
SELECT
    multiIf(old.symbol = '', 'added', new.symbol = '', 'removed', 'resized') AS change,
    toInt64(new.size) - toInt64(old.size) AS delta,
    substring(demangle(if(old.symbol = '', new.symbol, old.symbol)), 1, 140) AS name
FROM old FULL OUTER JOIN new ON old.symbol = new.symbol
WHERE old.size != new.size
  -- lambdas, string literals and jump tables are named by counters that shift with any change
  AND NOT match(if(old.symbol = '', new.symbol, old.symbol), '(\\.str|\\.llvm\\.|\\$_|_ZZ.*E\\d+_\\d+|Ul\\d+_|\\.cold|\\.L)')
ORDER BY abs(delta) DESC
LIMIT 50
SETTINGS allow_introspection_functions = 1, join_use_nulls = 0;
