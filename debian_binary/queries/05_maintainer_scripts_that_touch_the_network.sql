-- Install-time scripts that reach for the network. A postinst runs as root on every machine
-- that installs the package, before anyone has looked at what it does.
--
-- The `control` half of each .deb holds those scripts, so they can be read with the same LIKE
-- as anything else. Most hits are installer packages for software Debian cannot redistribute,
-- which download it at install time - contrib is where those live, and `component` in
-- debian_binary_packages says so.
SELECT
    f.package,
    p.component,
    f.path AS script,
    arrayFilter(l -> match(l, '\\b(wget|curl)\\b'), splitByChar('\n', f.content)) AS lines
FROM debian_binary_files AS f
INNER JOIN debian_binary_packages AS p USING (package, version, architecture)
WHERE f.member = 'control' AND f.path IN ('preinst', 'postinst', 'prerm', 'postrm', 'config')
  AND match(f.content, '\\b(wget|curl)\\b')
ORDER BY f.package, script
LIMIT 1000;
