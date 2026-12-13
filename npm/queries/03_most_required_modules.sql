-- What JavaScript reaches for, across four and a half million packages.
--
-- Both module systems at once: `require('x')` from CommonJS and `from 'x'` from ES modules.
-- Relative paths are dropped, so this is the external surface - what a package depends on
-- rather than how it is organised internally.
--
-- Counted by distinct packages, because one bundler importing `path` four thousand times
-- says less than four thousand packages importing it once. A scoped import keeps its scope:
-- `@babel/runtime` is one module, not `@babel`.
--
-- This reads lines, so an import inside a comment or a string counts the same as a live one,
-- and a minified bundle contributes every module it swallowed. Joining to `npm_files` and
-- excluding the minified would sharpen it considerably.
SELECT module,
       uniqExact(name) AS packages,
       round(100 * packages / (SELECT count() FROM npm_packages), 2) AS pct_of_packages
FROM
(
    SELECT name,
           coalesce(
               nullIf(extractGroups(line, 'require\\(\\s*[''"]([^''"]+)[''"]\\s*\\)')[1], ''),
               extractGroups(line, 'from\\s+[''"]([^''"]+)[''"]')[1]) AS spec,
           if(startsWith(spec, '@'),
              arrayStringConcat(arraySlice(splitByChar('/', spec), 1, 2), '/'),
              splitByChar('/', spec)[1]) AS module
    FROM npm_lines
    WHERE (position(line, 'require(') > 0 OR position(line, 'from ') > 0)
      AND match(line, 'require\\(\\s*[''"]|from\\s+[''"]')
)
WHERE module != '' AND NOT startsWith(module, '.') AND NOT startsWith(module, '/')
GROUP BY module
ORDER BY packages DESC
LIMIT 1000;
