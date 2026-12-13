-- The crates everyone depends on, and how small they are.
--
-- crates.io reports a download count per crate, and `downloads` here is the lifetime total
-- across every version. Sorting by it gives the ecosystem's real foundation - which turns out
-- to be dominated by very small crates doing one thing: a trait, a macro, a platform shim.
--
-- `lines_per_million_downloads` is the ratio worth looking at. `libc` and `syn` are at
-- opposite ends of it: one is a huge pile of platform constants that everything needs, the
-- other is a parser that every proc macro links against.
SELECT name,
       formatReadableQuantity(downloads) AS download_count,
       version,
       lines,
       files,
       round(lines / (downloads / 1000000.0), 1) AS lines_per_million_downloads,
       substring(description, 1, 44) AS what_it_is
FROM crates_io_crates
WHERE downloads > 1000000
ORDER BY downloads DESC
LIMIT 1000;
