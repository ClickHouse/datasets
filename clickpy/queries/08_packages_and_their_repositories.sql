-- The most downloaded packages and the GitHub repositories they come from. The link is what each project declared in its metadata.
SELECT d.project, d.downloads, r.repo_name
FROM (SELECT project, sum(count) AS downloads FROM clickpy_pypi_downloads GROUP BY project ORDER BY downloads DESC LIMIT 1000) AS d
LEFT JOIN clickpy_project_to_repo_name AS r USING (project)
ORDER BY d.downloads DESC;
