-- Which Python versions install numpy. The share of each minor version per year, the empty string being installers that do not say.
SELECT * FROM (
    SELECT year, python_minor, downloads, round(100 * downloads / sum(downloads) OVER (PARTITION BY year), 1) AS pct
    FROM (
        SELECT toYear(date) AS year, python_minor, sum(count) AS downloads
        FROM clickpy_pypi_downloads_per_day_by_version_by_python
        WHERE project = 'numpy'
        GROUP BY year, python_minor))
WHERE pct >= 1
ORDER BY year, python_minor
FORMAT Chart
SETTINGS chart_y = 'pct';
