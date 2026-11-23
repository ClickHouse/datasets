-- What is left of Python 2, six years after it ended.
--
-- Python 2 reached end of life on 2020-01-01. PyPI deletes nothing, so everything uploaded
-- before then is still installable and still here, which makes this corpus a reasonable
-- census of how much Python 2 code the world is still carrying.
--
-- The marker is the `print` STATEMENT - `print "hello"` - which is a syntax error in Python 3
-- and so cannot appear in code that runs on it. A project is counted as a holdout if its
-- newest release still has one.
--
-- Note the regex excludes `print(`: `print ("hello")` with a space is valid in both, and
-- counting it would be wrong. It also requires something after the space, so a bare `print`
-- on its own line - legal in Python 2, and a name reference in Python 3 - is left out.
SELECT uploaded_in AS year,
       count() AS projects_with_print_statements,
       round(100 * projects_with_print_statements /
             (SELECT count() FROM pypi_projects WHERE toYear(upload_time) = year), 1) AS pct_of_that_year
FROM
(
    SELECT p.name, toYear(p.upload_time) AS uploaded_in
    FROM pypi_projects AS p
    WHERE p.name IN (
        SELECT DISTINCT name FROM pypi_lines
        WHERE endsWith(path, '.py')
          AND match(line, '^\\s*print\\s+[^(\\s=]')
          AND NOT match(line, '^\\s*print\\s*\\(')
    )
)
GROUP BY year
ORDER BY year;
