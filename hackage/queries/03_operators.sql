-- Haskell's homemade punctuation.
--
-- Haskell lets you define an operator out of any run of symbol characters, and the community
-- has taken the offer. This finds operator DEFINITIONS - a line starting with an infix operator
-- in parentheses, or a fixity declaration - and counts how many distinct packages coined each.
--
-- The top of the list is the shared vocabulary that arrived through libraries: `<$>`, `<>`,
-- `.=`, `&`. Further down is the part nobody else can read.
--
-- This looks at lines, so a definition inside a comment or a string counts too; `(<|>)` quoted
-- in a haddock paragraph is indistinguishable from `(<|>)` defined, one line at a time. The
-- fixity form is the stricter half of the query for that reason.
SELECT operator,
       uniqExact(name) AS packages,
       count() AS definitions,
       any(concat(name, ':', path)) AS an_example
FROM
(
    SELECT name, path,
           coalesce(nullIf(extractGroups(line, '^\\(([^A-Za-z0-9\\s,)]+)\\)\\s*(?:::|=)')[1], ''),
                    extractGroups(line, '^infix[lr]?\\s+[0-9]\\s+`?([^A-Za-z0-9\\s`]+)`?\\s*$')[1]) AS operator
    FROM hackage_lines
    WHERE match(line, '^\\([^A-Za-z0-9\\s,)]+\\)\\s*(::|=)')
       OR match(line, '^infix[lr]?\\s+[0-9]\\s')
)
WHERE operator != '' AND NOT match(operator, '[A-Za-z0-9]')
GROUP BY operator
ORDER BY packages DESC
LIMIT 1000;
