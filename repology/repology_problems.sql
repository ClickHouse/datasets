-- The 796,471 things Repology thinks are wrong with a package, almost all of them dead links.
--
-- A problem is attached to one package in one repository, so the same dead homepage produces a
-- row for every distribution that still points at it - which is the useful shape: it says who
-- needs to fix it. `maintainer` is the address to tell, where the repository names one.
--
--   homepage_dead                                the homepage does not answer, with `code` in
--   download_dead                                `data` saying how it failed
--   homepage_permanent_https_redirect            the http:// URL should be https://
--   download_permanent_https_redirect
--   homepage_discontinued_google, _codeplex,     the host is gone for good: Google Code,
--   _gna, _cpan                                  CodePlex, Gna!, a CPAN author directory
--   homepage_sourceforge_missing_trailing_slash  a SourceForge URL that redirects
--   cpe_missing, cpe_unreferenced                the CPE binding is absent or points nowhere,
--                                                which is what stops CVE matching working
--
-- `data` is JSON and its keys depend on the type: `{url, code}` for a dead link, `{url,
-- target}` for a redirect, `{suggestions}` or `{cpe, suggestions}` for the CPE problems.
ATTACH TABLE datasets.repology_problems UUID 'd23bfd89-16ec-5706-9a23-1157ba09904e'
(
    project String,
    repo LowCardinality(String),
    name String COMMENT 'The package name in that repository',
    maintainer String COMMENT 'Who the repository says to tell; empty where it names nobody',
    type LowCardinality(String) COMMENT 'homepage_dead, cpe_missing, download_permanent_https_redirect, ...',
    package_id UInt32 COMMENT 'Joins to repology_packages within this snapshot',
    data String COMMENT 'JSON; the keys depend on type'
)
ENGINE = MergeTree
ORDER BY (project, repo, name, type)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
