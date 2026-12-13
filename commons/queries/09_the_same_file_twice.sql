-- Files that are byte-for-byte identical to another file.
--
-- `sha1` is MediaWiki's base-36 SHA-1 of the file contents, so equal values are the same
-- bytes. MediaWiki refuses an exact duplicate at upload, which makes the ones here
-- interesting: they arrived before the check, or under different names through different
-- import paths, or as the same scan uploaded by two institutions.
--
-- The group with the most copies is usually a blank or placeholder image that a hundred
-- bots uploaded independently.
SELECT sha1,
       count() AS copies,
       formatReadableSize(any(size)) AS size,
       any(media_type) AS media_type,
       arrayStringConcat(arraySlice(arraySort(groupArray(name)), 1, 4), ', ') AS examples
FROM commons_files
WHERE sha1 != ''
GROUP BY sha1
HAVING copies > 1
ORDER BY copies DESC
LIMIT 1000;
