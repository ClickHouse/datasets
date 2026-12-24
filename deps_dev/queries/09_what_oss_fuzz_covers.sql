-- The projects OSS-Fuzz fuzzes, and how much of each one its fuzzers reach.
--
-- Line coverage from the last OSS-Fuzz run deps.dev saw. A low number is not a verdict - some
-- of these are libraries whose parsers are fuzzed hard and whose other 90% is untouched - but
-- the list itself is the set of projects somebody thought worth fuzzing continuously.
SELECT
    name AS project,
    stars_count AS stars,
    ossfuzz_date AS last_run,
    ossfuzz_line_count AS lines,
    round(100 * ossfuzz_line_cover_count / nullIf(ossfuzz_line_count, 0), 1) AS pct_covered
FROM deps_dev_projects
WHERE ossfuzz_line_count > 0
ORDER BY lines DESC
LIMIT 1000;
