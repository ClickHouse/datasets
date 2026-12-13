-- The packages the rest of CRAN is built on.
--
-- `imports` is the field that matters: a package in Imports is loaded whenever the package is,
-- so it is a hard dependency. Suggests is optional and Depends is the older, looser form that
-- also attaches the dependency to the user's search path.
--
-- The version constraints are kept in the arrays - `rlang (>= 1.1.0)`, not `rlang` - because
-- throwing them away loses the interesting half. `splitByChar(' ', d)[1]` is what gets the bare
-- name back out when you want to count by package.
SELECT
    splitByChar(' ', arrayJoin(imports))[1] AS dependency,
    count() AS imported_by,
    round(100 * count() / (SELECT count() FROM cran_packages), 1) AS pct_of_cran,
    any((SELECT lines FROM cran_packages AS q WHERE q.package = dependency)) AS its_own_lines
FROM cran_packages
GROUP BY dependency
HAVING dependency != ''
ORDER BY imported_by DESC
LIMIT 1000;
