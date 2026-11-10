-- Which distributions ship the newest versions, and which are years behind.
--
-- The denominator is `num_projects_comparable`, not `num_projects`, and the difference
-- decides the answer. A project that only one repository family carries is classed `unique`
-- and can never be `newest`, because there is nothing to compare it against - so dividing by
-- the raw project count penalises a repository for carrying software nobody else has, which
-- is the opposite of what it deserves. `comparable` counts only the projects where somebody
-- else had an opinion.
--
-- Rolling distributions and the ports trees win, as they should. A frozen stable release
-- falls further behind every month it stays frozen, which is what it is for.
SELECT repo,
       description,
       family,
       num_projects_comparable AS comparable,
       num_projects_newest AS newest,
       round(100 * num_projects_newest / num_projects_comparable, 1) AS pct_newest,
       num_projects_vulnerable AS vulnerable,
       num_maintainers
FROM repology_repositories
WHERE state = 'active' AND type = 'repository' AND num_projects_comparable >= 5000
ORDER BY pct_newest DESC
LIMIT 30;
