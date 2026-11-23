-- Rust's editions, and how fast the ecosystem moves between them.
--
-- An edition is Rust's way of making breaking changes without splitting the language: a crate
-- declares `edition = "2021"` and the compiler applies that edition's rules, while crates on
-- different editions still link together. Nothing forces an upgrade, so the distribution is a
-- clean measure of ecosystem inertia.
--
-- Counted three ways, because they disagree: by crate, by download volume, and by when the
-- current version was published. A 2018-edition crate published last month is a different
-- thing from one last touched in 2019.
SELECT edition,
       count() AS crates,
       round(100 * count() / (SELECT count() FROM crates_io_crates), 1) AS pct_of_crates,
       formatReadableQuantity(sum(downloads)) AS downloads,
       formatReadableQuantity(sum(lines)) AS lines,
       toYear(min(version_created_at)) AS first_seen,
       countIf(version_created_at > now() - INTERVAL 1 YEAR) AS published_in_the_last_year
FROM crates_io_crates
WHERE edition != ''
GROUP BY edition
ORDER BY edition;
