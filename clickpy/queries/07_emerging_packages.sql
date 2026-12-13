-- Emerging packages, as ClickPy defines them. The most downloaded projects whose first download is less than six months old.
SELECT m.project, min(m.min_date) AS first_seen, any(d.downloads) AS downloads
FROM clickpy_pypi_downloads_max_min AS m
INNER JOIN (SELECT project, sum(count) AS downloads FROM clickpy_pypi_downloads GROUP BY project) AS d USING (project)
GROUP BY m.project
HAVING first_seen >= today() - INTERVAL 6 MONTH
ORDER BY downloads DESC
LIMIT 1000;
