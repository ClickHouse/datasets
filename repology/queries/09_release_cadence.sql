-- Which software releases most often, counting only releases that the packaging world
-- actually took up.
--
-- The naive version of this question - count rows in `repology_project_releases` per project -
-- returns Firefox at 1,918 "releases" a year and Emacs at 1,354, with version strings like
-- `6a856248`. Those are nightlies: rolling distributions package some projects from a VCS
-- branch, and every build is a new version string. Filtering on `spread >= 6` - at least six
-- repository families had the version when Repology recorded it - removes them, because
-- nobody's nightly reaches six families.
--
-- What is left is real, and some of it is startling. llama.cpp shipped 2,501 releases that
-- reached six families or more, 1,113 a year, which is roughly three a day sustained for two
-- years. Vim's 326 is the patch-release discipline it has had since the 1990s. boto3 and
-- botocore at 242 each, in lockstep, are AWS regenerating its SDK whenever any API changes.
--
-- `repology_version_events` starts in March 2022, so the span is at most that.
SELECT project,
       count() AS releases,
       round(365.25 * count() / dateDiff('day', min(ts), max(ts)), 1) AS per_year,
       round(avg(spread), 1) AS mean_families,
       argMax(versions[1], ts) AS newest,
       toDate(max(ts)) AS newest_seen
FROM repology_version_events
WHERE type = 'newest_update' AND spread >= 6
GROUP BY project
HAVING releases >= 20 AND dateDiff('day', min(ts), max(ts)) > 730
ORDER BY per_year DESC
LIMIT 25;
