-- The GitHub repository a PyPI project points at, as owner/name - the link from a package to its
-- source, and from there to github_events.
--
-- Derived from clickpy_projects with ClickPy's own expression: the first github.com URL among
-- project_urls and home_page. ClickPy keeps whichever upload its ReplacingMergeTree saw last; this
-- table takes the most recent upload that has such a URL, so a project that moved repositories
-- shows where it lives now. Projects that never declared a GitHub URL are absent.
--
-- `project` is the PEP 503 normalised name (lower case, runs of - _ . as one -), the form
-- clickpy_pypi.project has, so the two join directly. ClickPy keys its table on the name as
-- uploaded, which misses every project spelled with a capital, an underscore or a dot.
ATTACH TABLE datasets.clickpy_project_to_repo_name UUID '0152e656-6b1f-550f-ba15-cd24fb6bcce5'
(
    project String,
    repo_name String
)
ENGINE = MergeTree
ORDER BY project
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
