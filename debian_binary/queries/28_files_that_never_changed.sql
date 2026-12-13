-- Files that never changed across Debian releases. Byte-for-byte the same file at the same path,
-- in the most stable releases. Licence texts and word lists are expected; the interesting ones
-- are code.
--
-- The same sha256 at the same path in two releases is the same file, whatever package or version
-- shipped it - which is also how a release-to-release diff is written.
SELECT
    path,
    uniqExact(release) AS releases,
    arrayStringConcat(arraySort(x -> x.1, groupUniqArray((p.release_date, release))).2, ' ') AS in_releases,
    any(f.size) AS bytes,
    any(package) AS shipped_by
FROM debian_binary_release_files AS f
INNER JOIN
(
    SELECT DISTINCT release, release_date FROM debian_binary_release_packages
) AS p USING (release)
WHERE member = 'data' AND type = 'file' AND f.size > 1000
GROUP BY path, sha256
ORDER BY releases DESC, bytes DESC
LIMIT 1000
