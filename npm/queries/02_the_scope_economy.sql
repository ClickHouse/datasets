-- Who owns npm's namespaces.
--
-- A scoped package is `@scope/name`, and a scope is usually an organisation. Unscoped names
-- were first-come-first-served and the good ones went long ago, which is why almost every
-- package published by a company since about 2016 is scoped.
--
-- Counting by scope turns the flat namespace into something like an ownership map. The top
-- of it is a mixture of three things: the type-definition project `@types`, the big
-- frameworks splitting themselves into dozens of packages, and the enterprise registries
-- that publish thousands of tiny internal modules in public.
SELECT scope,
       count() AS packages,
       formatReadableQuantity(sum(lines)) AS total_lines,
       round(avg(lines)) AS mean_lines,
       countIf(deprecated != '') AS deprecated
FROM
(
    SELECT substring(name, 1, position(name, '/') - 1) AS scope, lines, deprecated
    FROM npm_packages
    WHERE startsWith(name, '@') AND position(name, '/') > 0
)
GROUP BY scope
ORDER BY packages DESC
LIMIT 1000;
