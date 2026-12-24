-- The repositories that publish the most packages, across all seven ecosystems.
--
-- One GitHub repository often publishes a whole family: a monorepo of scoped npm packages, a
-- multi-module Maven build. This counts distinct package names per repository, not versions,
-- and `relation_provenance` is worth looking at before trusting any single link - deps.dev
-- infers most of them from registry metadata and does not verify them.
SELECT
    project_name AS repository,
    uniqExact(system, name) AS packages,
    groupUniqArray(10)(system) AS systems
FROM deps_dev_package_version_to_project
WHERE project_type = 'GITHUB'
GROUP BY repository
ORDER BY packages DESC
LIMIT 1000;
