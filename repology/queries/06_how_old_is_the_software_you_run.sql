-- How old is the software each distribution ships, in days?
--
-- For every package, look up when its exact version first appeared in any repository anywhere,
-- and take the median across the distribution. The answer is an age, not a count, and it says
-- the thing the counters cannot: Arch's median package is a release from six months ago,
-- Debian stable's is from two and a half years ago, and Slackware 15.0's is from five.
--
--     arch                 178 days      debian_unstable      427
--     freebsd              324           fedora_44            487
--     opensuse_tumbleweed  331           ubuntu_26_04         676
--     openbsd              350           debian_13            928
--     alpine_3_24          362           slackware64_15_0    1778
--     nix_unstable         406
--
-- Two corrections make it honest. `repology_project_releases` starts on 2020-02-13, so a
-- version that already existed then carries that date and would be counted as exactly 2,462
-- days old however much older it really is - the median is taken over the dated ones only, and
-- `pct_dated` says how much of the repository that was. And shadow repositories are left out,
-- because PyPI shipping today's release of everything is not a fact about operating systems.
--
-- The join is written with `repology_project_releases` on the left because ClickHouse builds
-- its hash table from the right-hand side, and the filtered package list is a sixth the size.
SELECT p.repo AS repo,
       count() AS packages,
       round(100 * countIf(r.start_ts > '2020-02-14') / count(), 1) AS pct_dated,
       round(quantileIf(0.5)(dateDiff('day', r.start_ts, now()), r.start_ts > '2020-02-14')) AS median_age_days,
       round(quantileIf(0.9)(dateDiff('day', r.start_ts, now()), r.start_ts > '2020-02-14')) AS p90_age_days
FROM repology_project_releases AS r
INNER JOIN (
    SELECT project, version, repo
    FROM repology_packages
    WHERE NOT shadow AND status IN ('newest', 'outdated', 'legacy', 'devel')
) AS p ON r.project = p.project AND r.version = p.version
GROUP BY repo
HAVING packages >= 3000
ORDER BY median_age_days ASC
LIMIT 30;
