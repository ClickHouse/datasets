-- What Go imports, and how little of it is not the standard library.
--
-- Go's standard library is unusually broad - an HTTP server, TLS, JSON, templating and
-- testing all ship with the compiler - and the usual claim is that Go programs therefore
-- have few dependencies. This measures that: the most-imported paths across every module,
-- with the standard library separated out by the rule the toolchain itself uses, which is
-- that a path with no dot in its first component is standard.
--
-- Import lines are matched inside the parenthesised `import ( ... )` block as well as the
-- single-line form, by looking for a quoted path on a line of its own; that over-matches
-- slightly on string constants, which is why the counts are by module rather than by line.
SELECT if(position(splitByChar('/', path)[1], '.') = 0, 'standard library', 'external') AS kind,
       path AS import_path,
       uniqExact(name) AS modules,
       round(100 * modules / (SELECT count() FROM go_modules), 2) AS pct_of_modules
FROM
(
    SELECT name,
           extractGroups(line, '^\\s*(?:[a-z_][a-zA-Z0-9_]*\\s+)?"([a-z][a-zA-Z0-9_./-]*)"\\s*$')[1] AS path
    FROM go_lines
    WHERE endsWith(path, '.go') AND match(line, '^\\s*(?:[a-z_][a-zA-Z0-9_]*\\s+)?"[a-z]')
)
WHERE path != '' AND position(path, '/') + position(path, '.') > 0
GROUP BY kind, import_path
ORDER BY modules DESC
LIMIT 1000;
