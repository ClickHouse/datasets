-- The shared build logic, and how much of the tree leans on each piece.
--
-- An eclass is Gentoo's answer to every ebuild repeating itself: a bash library that a recipe
-- pulls in with `inherit`. `distutils-r1` knows how to build a Python package, `cmake` knows
-- cmake, `toolchain-funcs` knows how to ask the compiler questions portably.
--
-- The count is therefore a blast radius. Changing `toolchain-funcs` touches a seventh of the
-- tree, which is why Gentoo's eclasses carry deprecation cycles that outlast most distros'
-- release cycles.
--
-- `own_lines` is the size of the eclass itself, joined from the file inventory: the ratio
-- between a few hundred lines of eclass and the thousands of ebuilds that inherit it is the
-- whole argument for having them.
SELECT e.eclass,
       e.ebuilds,
       e.packages,
       f.lines AS own_lines
FROM
(
    SELECT arrayJoin(inherit) AS eclass,
           count() AS ebuilds,
           uniqExact(concat(category, '/', package)) AS packages
    FROM gentoo_ebuilds
    GROUP BY eclass
) AS e
LEFT JOIN gentoo_files AS f ON f.path = concat('eclass/', e.eclass, '.eclass')
ORDER BY e.ebuilds DESC
LIMIT 1000;
