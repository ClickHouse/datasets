-- Stars against how many crates actually depend on you.
--
-- The two measure different things and the gap is the interesting part: infrastructure nobody
-- stars sits in everything, and the crates people star are often applications nothing depends
-- on. Projects with no GitHub link drop out of the join.
WITH crates AS (
    SELECT name, uniqExact(dependent_name) AS dependent_packages
    FROM deps_dev_dependents WHERE system = 'CARGO'
    GROUP BY name
    HAVING dependent_packages >= 100
)
SELECT
    c.name AS crate,
    p.name AS repository,
    p.stars_count AS stars,
    c.dependent_packages AS dependent_packages,
    round(c.dependent_packages / nullIf(p.stars_count, 0), 2) AS dependents_per_star
FROM crates AS c
INNER JOIN (
    SELECT DISTINCT name, project_name FROM deps_dev_package_version_to_project
    WHERE system = 'CARGO' AND project_type = 'GITHUB'
) AS link ON link.name = c.name
INNER JOIN deps_dev_projects AS p ON p.name = link.project_name AND p.type = 'GITHUB'
ORDER BY dependents_per_star DESC
LIMIT 1000;
