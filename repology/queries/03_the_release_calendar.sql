-- How much free software is released, month by month, as the packagers see it.
--
-- One row of `repology_version_events` is "the newest known version of this project became
-- that" - so this counts releases that somebody actually packaged, which trails the real
-- release by hours or weeks and misses anything nobody picked up at all. It is still the
-- closest thing there is to a release rate for free software as a whole, and it is rising:
-- 406,564 in 2022, 614,072 in the first ten months of 2026, about 1,900 a day now.
--
-- The series starts in March 2022, when Repology rebuilt the table without backfilling it.
--
-- `spread` is how many repository families had the version at the moment it was recorded. A
-- high average means releases are being picked up by many distributions at once, which
-- happens when the language indexes - PyPI, crates.io - are the first to see them.
SELECT toStartOfMonth(ts) AS month,
       count() AS new_versions,
       uniqExact(project) AS projects,
       countIf(type = 'devel_update') AS development_branch,
       round(avg(spread), 2) AS mean_families
FROM repology_version_events
WHERE ts < toStartOfMonth(now())
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'new_versions, projects, development_branch';
