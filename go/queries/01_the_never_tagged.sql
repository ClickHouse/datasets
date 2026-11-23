-- How much of Go has never cut a release.
--
-- Go lets you depend on a module that has no version tags at all. The module system invents
-- one: a PSEUDO-VERSION, `v0.0.0-20190404164418-38d8ce5564a5`, encoding the commit's date
-- and hash. It works, it is reproducible, and it means an author never has to decide that
-- anything is finished.
--
-- A module whose newest version is still a pseudo-version has never tagged a release in its
-- life. This counts them against the ones that have, by the year they were last published,
-- which shows whether the habit is fading or not.
SELECT toYear(published_at) AS year,
       count() AS modules,
       countIf(match(version, '^v0\\.0\\.0-[0-9]{14}-')) AS never_tagged,
       round(100 * never_tagged / count(), 1) AS pct_never_tagged,
       countIf(startsWith(version, 'v0.') AND NOT match(version, '^v0\\.0\\.0-')) AS still_v0,
       countIf(endsWith(version, '+incompatible')) AS incompatible
FROM go_modules
WHERE published_at > '2013-01-01'
GROUP BY year
ORDER BY year;
