-- Grep every line of every package in Debian at once.
--
-- `gets()` cannot be used safely - it has no way to know how big the buffer is - and C11 removed
-- it from the language. This finds every call still sitting in the source Debian ships, with the
-- file and line, across every package at once.
--
-- Swap the pattern for whatever you are actually looking for. A scan of a few billion lines is
-- not free, but it is one query rather than a week of cloning repositories.
SELECT
    package,
    archive,
    path,
    line_number,
    trim(BOTH ' ' FROM line) AS code
FROM debian_lines
WHERE (path LIKE '%.c' OR path LIKE '%.h' OR path LIKE '%.cc' OR path LIKE '%.cpp')
  AND match(line, '(^|[^A-Za-z0-9_])gets\s*\(')
  AND line NOT LIKE '%fgets%'
  AND line NOT LIKE '%_gets%'
ORDER BY package, path, line_number
LIMIT 50;
