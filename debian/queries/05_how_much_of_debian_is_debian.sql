-- How much of a Debian package is Debian's own work.
--
-- Upstream ships a release; Debian adds a `debian/` directory to turn it into something an
-- operating system can build, install and remove. This measures that ratio per package.
--
-- Most packages are a thin layer over a large upstream. The interesting rows are at both ends:
-- packages where Debian's packaging is a meaningful fraction of the whole are usually either
-- tiny upstreams or heavily patched ones, and the native packages at the very top are Debian's
-- own software, where there is no upstream to be a fraction of.
SELECT
    f.package,
    f.version,
    p.format,
    sumIf(f.lines, f.archive = 'debian') AS debian_lines,
    sumIf(f.lines, f.archive != 'debian') AS upstream_lines,
    round(100 * sumIf(f.lines, f.archive = 'debian') / greatest(1, sum(f.lines)), 1) AS pct_debian
FROM debian_files AS f
INNER JOIN debian_packages AS p ON p.package = f.package AND p.version = f.version
WHERE f.skipped = ''
GROUP BY f.package, f.version, p.format
HAVING upstream_lines > 10000
ORDER BY pct_debian DESC
LIMIT 1000;
