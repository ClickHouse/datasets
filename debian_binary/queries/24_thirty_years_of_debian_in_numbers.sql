-- Thirty years of Debian in numbers, one row per stable release. How many binary packages, how
-- big the .debs were, how much they install, and how many files that is - of which how many are
-- ELF objects. One architecture per release, the PC one, so the rows compare like with like:
-- i386 until sarge, amd64 from etch.
SELECT
    p.release AS release,
    p.version AS version,
    p.released AS released,
    p.packages AS packages,
    formatReadableSize(p.deb_bytes) AS debs,
    formatReadableSize(p.installed_kib * 1024) AS installed,
    f.files AS files,
    f.elf AS elf_files,
    bar(p.packages, 0, 70000, 30) AS growth
FROM
(
    SELECT release, any(release_version) AS version, any(release_date) AS released, count() AS packages,
           sum(deb_size) AS deb_bytes, sum(installed_size) AS installed_kib
    FROM debian_binary_release_packages
    GROUP BY release
) AS p
INNER JOIN
(
    SELECT release, countIf(type = 'file') AS files, countIf(startsWith(head, '\x7fELF')) AS elf
    FROM debian_binary_release_files
    WHERE member = 'data'
    GROUP BY release
) AS f USING (release)
ORDER BY released
