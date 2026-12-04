-- Thirty years of Debian's source, one row per stable release. Source packages, tarball bytes,
-- files and lines, and how much of it is Debian's own packaging rather than upstream code.
SELECT
    p.release AS release,
    p.version AS version,
    p.released AS released,
    p.packages AS source_packages,
    formatReadableSize(p.tarballs) AS tarballs,
    f.files AS files,
    f.total_lines AS lines,
    round(f.debian_lines / f.total_lines * 100, 2) AS debian_pct,
    bar(f.total_lines, 0, max(f.total_lines) OVER (), 30) AS growth
FROM
(
    SELECT release, any(release_version) AS version, any(release_date) AS released,
           count() AS packages, sum(archive_bytes) AS tarballs
    FROM debian_release_packages
    GROUP BY release
) AS p
INNER JOIN
(
    SELECT release, count() AS files, sum(lines) AS total_lines,
           sumIf(lines, archive IN ('debian', 'diff')) AS debian_lines
    FROM debian_release_files
    GROUP BY release
) AS f USING (release)
ORDER BY released
