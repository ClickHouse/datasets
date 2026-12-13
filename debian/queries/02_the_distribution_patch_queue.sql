-- Everything Debian changes about the software it ships.
--
-- `archive = 'debian'` is the `.debian.tar.xz` and nothing else: the packaging, the build rules,
-- the changelog, and - under `debian/patches/` - every change the distribution carries against
-- the upstream release. That patch queue is a corpus that exists nowhere else. It is the
-- accumulated difference between what upstreams ship and what an operating system can actually
-- integrate: portability fixes, security backports, hard-coded paths, license problems removed.
--
-- The packages at the top of this list are the ones Debian has to work hardest to carry.
-- Grouped by (package, version), not by package: sid carries several source versions of 1,527
-- packages at once, and their patch queues are different things.
SELECT
    package,
    version,
    countIf(startsWith(path, 'debian/patches/')) AS patch_files,
    sumIf(lines, startsWith(path, 'debian/patches/')) AS patch_lines,
    sum(lines) AS all_packaging_lines
FROM debian_files
WHERE archive = 'debian' AND skipped = ''
GROUP BY package, version
HAVING patch_files > 0
ORDER BY patch_lines DESC
LIMIT 1000;
