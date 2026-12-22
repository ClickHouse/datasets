-- How much of Python is typed now.
--
-- Annotations arrived in 3.0 for arguments and 3.6 for variables, and for years nobody used
-- them. This measures the two halves separately: a project that merely imports `typing` has
-- thought about it, a project whose function signatures carry annotations has done it.
--
-- `annotated_defs` matches `def f(x: int) -> str:` - a `->` return annotation or a `name:`
-- inside the parameter list - against `plain_defs` for everything else. The ratio is the
-- interesting number, because the absolute count just tracks how big a project is.
--
-- Caveat worth stating: this reads lines, so a `def` whose signature wraps across several
-- lines has only its first line examined, and a multi-line signature with annotations
-- further down is counted as plain. That undercounts, and it undercounts most in exactly
-- the heavily-typed code that needs the room.
--
-- One project in four, picked by a hash of its name: the shares are the same as over all of
-- them, for a quarter of the source text. Drop the `cityHash64` condition to count them all.
SELECT bucket,
       count() AS projects,
       round(100 * projects / sum(count()) OVER (), 1) AS pct
FROM
(
    SELECT name,
           countIf(match(line, '^\\s*(async\\s+)?def\\s')) AS defs,
           countIf(match(line, '^\\s*(async\\s+)?def\\s') AND
                   (position(line, '->') > 0 OR match(line, '\\([^)]*[A-Za-z_][A-Za-z0-9_]*\\s*:'))) AS annotated
    FROM pypi_lines
    WHERE cityHash64(name) % 4 = 0 AND endsWith(path, '.py') AND match(line, '^\\s*(async\\s+)?def\\s')
    GROUP BY name
    HAVING defs >= 10
)
GROUP BY multiIf(annotated = 0, 'no annotations at all',
                 annotated / defs < 0.25, 'under a quarter annotated',
                 annotated / defs < 0.75, 'a quarter to three quarters',
                 annotated < defs, 'nearly all annotated',
                 'every def annotated') AS bucket
ORDER BY projects DESC;
