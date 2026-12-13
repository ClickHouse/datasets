-- What each source package turns into. Lines of source in, bytes of installed files out, joined
-- through the source dataset.
--
-- `source` and `source_version` in debian_binary_packages are the key of debian_packages, so
-- the two datasets join exactly. The ratio is a rough measure of what a build does with its
-- input: a compiler turns a few million lines into a few hundred megabytes; a font or a game's
-- data is almost all bytes and no lines. The gcc-*-cross sources look the same for another
-- reason: they are packaging only, and build from the gcc source package's own tarball.
SELECT
    b.source,
    count() AS binaries,
    formatReadableSize(sum(b.bytes)) AS installed,
    formatReadableQuantity(any(s.lines)) AS source_lines,
    round(sum(b.bytes) / nullIf(any(s.lines), 0)) AS bytes_per_line
FROM debian_binary_packages AS b
INNER JOIN debian_packages AS s ON s.package = b.source AND s.version = b.source_version
GROUP BY b.source
ORDER BY sum(b.bytes) DESC
LIMIT 1000;
