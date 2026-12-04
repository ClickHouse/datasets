-- The Go toolchains Debian's Go programs were built with. Every Go binary since 1.18 embeds its
-- build info in .go.buildinfo.
--
-- Go links everything statically, the standard library included, so a Go binary carries the
-- security fixes of the toolchain that built it and no later ones - a fix to crypto/tls or
-- net/http reaches a user only when the program is rebuilt. This is the spread of toolchains in
-- one snapshot of unstable; `programs` counts distinct binaries, `packages` the packages that
-- ship them.
SELECT
    e.go_version,
    count() AS programs,
    uniqExact(f.package) AS packages,
    any(f.path) AS example
FROM debian_binary_elf AS e
INNER JOIN
(
    SELECT sha256, any(package) AS package, any(path) AS path FROM debian_binary_files
    WHERE member = 'data' AND type = 'file' AND startsWith(head, '\x7fELF')
    GROUP BY sha256
) AS f USING (sha256)
WHERE e.go_version != ''
GROUP BY e.go_version
ORDER BY programs DESC;
