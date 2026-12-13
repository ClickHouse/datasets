-- Grep every line of every package in Debian at once.
--
-- `gets()` cannot be used safely - it has no way to know how big the buffer is - and C11 removed
-- it from the language. This finds every call still sitting in the source Debian ships, with the
-- file and line, across every package at once.
--
-- Swap the pattern for whatever you are actually looking for. A scan of a few billion lines is
-- not free, but it is one query rather than a week of cloning repositories.
--
-- It is a grep, with a grep's limits: `line` has no idea whether it is code, a comment or a
-- string, so a file warning you never to call gets() comes back alongside the files that do.
-- 0ad's Decompose.cpp is a third kind of answer - it defines `gets` as a matrix macro.
-- The character class does the exclusion on its own. `[^A-Za-z0-9_]` before `gets` rejects
-- `fgets(` and `my_gets(` already, so no NOT LIKE is needed - and a NOT LIKE here is a trap:
-- `_` is a single-character wildcard, so `NOT LIKE '%_gets%'` reads as "not: any character then
-- gets", which throws away every indented call as well. This query had both, and the broken one
-- made it match only a `gets(` in column one with nothing before it. It returned almost nothing
-- and looked like it worked.
SELECT
    package,
    archive,
    path,
    line_number,
    trim(BOTH ' ' FROM line) AS code
FROM debian_lines
WHERE (path LIKE '%.c' OR path LIKE '%.h' OR path LIKE '%.cc' OR path LIKE '%.cpp')
  AND match(line, '(^|[^A-Za-z0-9_])gets\s*\(')
ORDER BY package, path, line_number
LIMIT 1000;
