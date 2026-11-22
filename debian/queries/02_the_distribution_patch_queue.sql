-- Everything Debian changes about the software it ships.
--
-- `archive = 'debian'` is the `.debian.tar.xz` and nothing else: the packaging, the build rules,
-- the changelog, and - under `debian/patches/` - every change the distribution carries against
-- the upstream release. That patch queue is a corpus that exists nowhere else. It is the
-- accumulated difference between what upstreams ship and what an operating system can actually
-- integrate: portability fixes, security backports, hard-coded paths, licence problems removed.
--
-- The packages at the top of this list are the ones Debian has to work hardest to carry.
SELECT
    package,
    countIf(startsWith(path, 'debian/patches/')) AS patch_files,
    sumIf(lines, startsWith(path, 'debian/patches/')) AS patch_lines,
    sum(lines) AS all_packaging_lines,
    (SELECT lines FROM debian_packages AS p WHERE p.package = debian_files.package) AS total_lines
FROM debian_files
WHERE archive = 'debian' AND skipped = ''
GROUP BY package
HAVING patch_files > 0
ORDER BY patch_lines DESC
LIMIT 30;
