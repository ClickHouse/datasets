-- The life of `ls` across every stable release. Which package shipped it, at what version, how
-- big it was, and what the ELF header says about it. It is /bin/ls until bookworm's /usr merge
-- and /usr/bin/ls after.
SELECT
    f.release AS release,
    p.release_date AS released,
    f.package AS package,
    f.version AS version,
    f.path AS path,
    f.size AS bytes,
    multiIf(startsWith(f.head, '\x7fELF'), 'ELF', startsWith(f.head, '#!'), 'script', 'a.out or other') AS format,
    e.machine AS machine,
    e.needed AS needs,
    e.pie AS pie,
    bar(f.size, 0, 200000, 30) AS size_bar
FROM debian_binary_release_files AS f
INNER JOIN debian_binary_release_packages AS p USING (release, package, version, architecture)
LEFT JOIN debian_binary_elf AS e ON e.sha256 = f.sha256
WHERE f.path IN ('/bin/ls', '/usr/bin/ls') AND f.member = 'data' AND f.type = 'file'
ORDER BY released, path
