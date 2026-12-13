-- Who carries the distribution.
--
-- `maintainer` is one person or one team per source package, in `Name <email>` form. Teams -
-- the Debian Python team, the Games team, Debian Med - hold the long tail of packages together;
-- individuals hold a surprising amount of it alone.
--
-- Counting lines as well as packages changes the picture entirely: maintaining a hundred small
-- Perl modules and maintaining one toolchain are the same number in the first column and very
-- different in the second.
SELECT
    maintainer,
    count() AS packages,
    sum(lines) AS total_lines,
    formatReadableSize(sum(archive_bytes)) AS archive_size,
    arraySlice(arraySort(x -> -x.2, groupArray((package, lines))), 1, 3).1 AS largest
FROM debian_packages
GROUP BY maintainer
ORDER BY packages DESC
LIMIT 1000;
