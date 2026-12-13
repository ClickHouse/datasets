-- The vocabulary of optional features.
--
-- A USE flag is Gentoo's unit of build-time choice: `IUSE="X sqlite test"` says a package can
-- be built with or without each. Because the whole distribution is compiled per machine, these
-- are real switches rather than the "build everything and let the user not use it" of a binary
-- distribution.
--
-- The top of this list is a decent map of what people most often want to leave out, and it is
-- dominated by the things that drag in the heaviest dependency trees: a GUI, a documentation
-- toolchain, a test suite.
SELECT flag,
       uniqExact(concat(category, '/', package)) AS packages,
       round(100 * packages / (SELECT count() FROM gentoo_packages), 1) AS pct_of_tree
FROM (SELECT category, package, arrayJoin(iuse) AS flag FROM gentoo_ebuilds)
WHERE flag != ''
GROUP BY flag
ORDER BY packages DESC
LIMIT 1000;
