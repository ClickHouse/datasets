-- What Python actually imports, across a million packages.
--
-- The top of this list is the real standard library: not what `python -c 'help("modules")'`
-- lists, but what a million authors reached for. `os`, `sys`, `re`, `json` and `typing` are
-- the shared vocabulary; `numpy` and `requests` sit among them without being in the standard
-- library at all, which is the point.
--
-- Counted by distinct projects rather than by lines, because one package importing `os` in
-- four hundred modules says less than four hundred packages importing it once. Only the
-- top-level module is taken, so `os.path` counts as `os` and `numpy.linalg` as `numpy`.
--
-- Matching is on an import line, and a line is all this dataset knows: an import inside a
-- docstring, a comment or a `if False:` block counts the same as a live one.
SELECT module,
       uniqExact(name) AS projects,
       count() AS import_lines,
       round(100 * projects / (SELECT count() FROM pypi_projects), 1) AS pct_of_projects
FROM
(
    SELECT name,
           splitByChar('.', coalesce(
               nullIf(extractGroups(line, '^\\s*import\\s+([A-Za-z_][A-Za-z0-9_.]*)')[1], ''),
               extractGroups(line, '^\\s*from\\s+([A-Za-z_][A-Za-z0-9_.]*)\\s+import')[1]))[1] AS module
    FROM pypi_lines
    WHERE match(line, '^\\s*(import|from)\\s+[A-Za-z_]')
)
WHERE module != ''
GROUP BY module
ORDER BY projects DESC
LIMIT 1000;
