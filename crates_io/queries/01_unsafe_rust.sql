-- How much of Rust is not safe Rust.
--
-- Rust's guarantee is that safe code cannot cause undefined behaviour, and the escape hatch
-- is spelled `unsafe` so it can be audited and grepped for. This counts it across every crate
-- on the registry, which makes it one of the few questions about a language that can be
-- answered rather than argued about.
--
-- Weighting by downloads is the interesting part. The share of CRATES containing `unsafe` and
-- the share of INSTALLS that pull in a crate containing it are very different numbers,
-- because the crates everyone depends on are disproportionately the ones doing the
-- low-level work.
--
-- `unsafe` in a comment or a string counts here too: this reads lines, and a line is all it
-- knows. `#![forbid(unsafe_code)]` is counted separately and is the cleaner signal - a crate
-- that declares it cannot contain unsafe at all.
SELECT kind,
       count() AS crates,
       round(100 * count() / (SELECT count() FROM crates_io_crates), 1) AS pct_of_crates,
       formatReadableQuantity(sum(downloads)) AS download_count,
       round(100 * sum(downloads) / (SELECT sum(downloads) FROM crates_io_crates), 1) AS pct_of_downloads
FROM
(
    SELECT c.name, c.downloads,
           multiIf(u.forbids > 0, 'forbids unsafe outright',
                   u.unsafes > 100, 'over 100 unsafe lines',
                   u.unsafes > 0, 'some unsafe',
                   'no unsafe') AS kind
    FROM crates_io_crates AS c
    LEFT JOIN
    (
        SELECT name,
               countIf(match(line, '\\bunsafe\\s*(\\{|fn|impl|trait)')) AS unsafes,
               countIf(position(line, 'forbid(unsafe_code)') > 0) AS forbids
        FROM crates_io_lines
        WHERE endsWith(path, '.rs')
          AND (position(line, 'unsafe') > 0)
        GROUP BY name
        SETTINGS max_bytes_before_external_group_by = 4000000000
    ) AS u ON u.name = c.name
)
GROUP BY kind
ORDER BY crates DESC;
