-- The setuid-root programs of every release. The binaries that run as root whoever starts them,
-- and so the ones a local attacker looks at first: how many there were, and which ones stayed.
SELECT
    release,
    any(p.release_date) AS released,
    count() AS setuid_files,
    uniqExact(package) AS packages,
    arrayStringConcat(arraySlice(arraySort(groupUniqArray(path)), 1, 12), ' ') AS some_of_them
FROM debian_binary_release_files AS f
INNER JOIN
(
    SELECT DISTINCT release, release_date FROM debian_binary_release_packages
) AS p USING (release)
WHERE member = 'data' AND type = 'file' AND bitAnd(mode, 2048) != 0 AND uid = 0
GROUP BY release
ORDER BY released
