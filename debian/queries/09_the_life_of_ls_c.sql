-- The source of `ls` across every stable release. GNU ls lived in fileutils until coreutils
-- absorbed it in 2003; this follows src/ls.c through both, with its size and a hash of its text,
-- so a release that shipped the same file as the one before shows the same hash.
SELECT
    f.release AS release,
    any(r.release_date) AS released,
    f.package AS package,
    f.version AS version,
    any(f.lines) AS lines,
    any(f.size) AS bytes,
    hex(substring(reinterpretAsString(cityHash64(groupArray(l.line))), 1, 4)) AS text_hash,
    bar(any(f.lines), 0, 6000, 30) AS size_bar
FROM debian_release_files AS f
INNER JOIN debian_release_lines AS l
    ON l.release = f.release AND l.package = f.package AND l.archive = f.archive AND l.path = f.path
INNER JOIN (SELECT DISTINCT release, release_date FROM debian_release_packages) AS r
    ON r.release = f.release
WHERE f.package IN ('fileutils', 'coreutils') AND f.path = 'src/ls.c' AND f.archive IN ('upstream', 'native')
  AND l.package IN ('fileutils', 'coreutils') AND l.path = 'src/ls.c'
GROUP BY f.release, f.package, f.version
ORDER BY released
