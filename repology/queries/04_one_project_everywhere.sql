-- curl, in every repository that has it: the page repology.org exists to show.
--
-- This is the shape of the whole dataset in one query. The versions disagree because the
-- distributions disagree about when to freeze, and `status` is Repology's verdict on each -
-- reached by comparing the version against every other repository's with libversion, which is
-- the part that is harder than it looks.
--
-- `legacy` rather than `outdated` means the old version is deliberately kept beside a newer
-- one. `rolling` means the package is built from a git branch and is not comparable at all.
SELECT status,
       version,
       count() AS repositories,
       uniqExact(family) AS families,
       arrayStringConcat(arraySlice(arraySort(groupUniqArray(repo)), 1, 8), ', ') AS examples
FROM repology_packages
WHERE project = 'curl'
GROUP BY status, version
ORDER BY families DESC, version DESC;
