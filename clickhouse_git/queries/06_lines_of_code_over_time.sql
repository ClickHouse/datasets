-- Lines of code of the ClickHouse repository by language on the first day of every year.
SELECT toYear(time) AS year, language, sum(code) AS code_lines, count() AS files
FROM clickhouse_files WHERE toDayOfYear(time) = 1 AND language IN ('C++', 'C Header', 'Python', 'SQL', 'Shell', 'Markdown')
GROUP BY year, language ORDER BY year, code_lines DESC
FORMAT Chart
SETTINGS chart_y = 'code_lines';
