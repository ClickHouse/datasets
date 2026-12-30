-- The six tables and the snapshot they all came from.
--
-- Every row of every table carries the same date, so one row out of each is enough to show it,
-- and the counts come from the table metadata rather than a scan. If the six dates ever
-- disagree, a load was interrupted between the swaps.
SELECT * FROM (
SELECT 'deps_dev_dependency_graph_edges' AS table, (SELECT snapshot FROM deps_dev_dependency_graph_edges LIMIT 1) AS snapshot, count() AS rows FROM deps_dev_dependency_graph_edges
UNION ALL SELECT 'deps_dev_dependencies', (SELECT snapshot FROM deps_dev_dependencies LIMIT 1), count() FROM deps_dev_dependencies
UNION ALL SELECT 'deps_dev_dependents', (SELECT snapshot FROM deps_dev_dependents LIMIT 1), count() FROM deps_dev_dependents
UNION ALL SELECT 'deps_dev_package_version_hashes', (SELECT snapshot FROM deps_dev_package_version_hashes LIMIT 1), count() FROM deps_dev_package_version_hashes
UNION ALL SELECT 'deps_dev_package_version_to_project', (SELECT snapshot FROM deps_dev_package_version_to_project LIMIT 1), count() FROM deps_dev_package_version_to_project
UNION ALL SELECT 'deps_dev_projects', (SELECT snapshot FROM deps_dev_projects LIMIT 1), count() FROM deps_dev_projects
)
ORDER BY rows DESC;
