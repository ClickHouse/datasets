-- Who carries the tree, and how much of it has nobody.
--
-- Every package in Gentoo has a `metadata.xml`, and it names the maintainers by email or says
-- plainly that there are none. 2,170 of 19,474 packages are maintainer-needed - over a tenth
-- of the distribution is unowned, and Gentoo states that in the repository rather than
-- leaving it to be inferred.
--
-- `type` separates a person from a project: `@gentoo.org` herds like `sci-mathematics` or
-- `python` are teams, and they hold the load that would otherwise be unowned.
SELECT maintainer,
       count() AS packages,
       round(100 * packages / (SELECT count() FROM gentoo_packages), 2) AS pct_of_tree,
       sum(ebuilds) AS ebuilds,
       arrayStringConcat(arraySlice(arraySort(groupUniqArray(category)), 1, 4), ', ') AS mostly
FROM (SELECT category, ebuilds, arrayJoin(maintainers) AS maintainer FROM gentoo_packages)
GROUP BY maintainer
ORDER BY packages DESC
LIMIT 1000;
