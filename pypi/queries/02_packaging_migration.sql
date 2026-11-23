-- Python's twenty-year argument about how to describe a package, as a census.
--
-- `setup.py` is executable: installing a package meant running its author's code. `setup.cfg`
-- made the common case declarative. `pyproject.toml` (PEP 518, 2016; PEP 621, 2020) finally
-- made it standard, and the ecosystem has been migrating ever since - slowly, because every
-- abandoned package on PyPI still ships whatever was current when it was abandoned.
--
-- This counts which of the three each project's sdist carries, at the top level only, so a
-- vendored dependency's setup.py does not count for its host.
WITH files AS
(
    SELECT name,
           maxIf(1, path = 'setup.py') AS has_setup_py,
           maxIf(1, path = 'setup.cfg') AS has_setup_cfg,
           maxIf(1, path = 'pyproject.toml') AS has_pyproject
    FROM pypi_files
    WHERE path IN ('setup.py', 'setup.cfg', 'pyproject.toml')
    GROUP BY name
)
SELECT multiIf(has_pyproject AND NOT has_setup_py, 'pyproject.toml only',
               has_pyproject AND has_setup_py, 'pyproject.toml + setup.py',
               has_setup_py AND has_setup_cfg, 'setup.py + setup.cfg',
               has_setup_py, 'setup.py only',
               has_setup_cfg, 'setup.cfg only',
               'none of the three') AS packaging,
       count() AS projects,
       round(100 * projects / (SELECT count() FROM pypi_projects), 1) AS pct
FROM files
GROUP BY packaging
ORDER BY projects DESC;
