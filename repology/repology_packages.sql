-- Every package in every repository Repology tracks: 5.1 million rows, 670 repositories.
--
-- One row is one package *as one repository publishes it* - `firefox` in Debian 13, `firefox`
-- in FreeBSD ports and `firefox` in Homebrew are three rows. What ties them together is
-- `project`, the name Repology decided they are all the same thing under, and that decision
-- is the point of the service: distributions disagree about names (`firefox`, `firefox-esr`,
-- `MozillaFirefox`), so a hand-written ruleset merges and splits them until one name means
-- one upstream project.
--
-- `version` is the upstream version with the packaging epoch and revision taken off;
-- `origversion` is what the repository actually said and `rawversion` what the parser read
-- before normalisation. Compare versions with `version`, quote `origversion`.
--
-- `status` is Repology's verdict on this version, reached by comparing it against every other
-- repository's:
--
--   newest     the newest version anybody has
--   devel      the newest development version, where the project has a devel branch
--   unique     the only repository carrying this project at all, so nothing to compare with
--   outdated   somebody has a newer one
--   legacy     outdated, but deliberately kept beside a newer one - python2, gtk2
--   rolling    tracked from a VCS branch, so always current and never comparable
--   noscheme   the project has no versioning scheme worth comparing
--   incorrect  a version that was never released, or is missing its alpha/beta qualifier
--   untrusted  from a source known to invent versions
--   ignored    excluded from the comparison for some other reason
--
-- Counting how far behind a distribution is means counting `status` over its packages, and the
-- honest denominator is `newest + devel + outdated + legacy` - everything else was never
-- compared. `repology_repositories` has that arithmetic done.
--
-- `shadow` marks a repository that does not count on its own: a package that exists only in
-- shadow repositories does not make its project exist. Overlays and third-party trees are
-- shadow, and so are the language indexes; a distribution's own archive is not. 1.39 million
-- of the 5.08 million rows here are shadow, 626,000 of them from PyPI alone.
--
-- `package_id` is the row's identity *within one daily dump*, and is what
-- `repology_problems.package_id` points at. Upstream regenerates it; do not store it.
ATTACH TABLE datasets.repology_packages UUID '18551258-0b46-5195-ac4a-7e5e8267711c'
(
    project String COMMENT 'The Repology project: the name under which packages from different repositories are the same software',
    repo LowCardinality(String) COMMENT 'The repository - debian_13, freebsd, aur, pypi',
    family LowCardinality(String) COMMENT 'Repositories sharing an ancestry count once per family: debian_12 and ubuntu_24_04 are both debuntu',
    subrepo LowCardinality(String) COMMENT 'The component within the repository - main, contrib, non-free, AppStream',
    name String COMMENT 'The package name, where the repository has only one',
    srcname String COMMENT 'The source package name, where source and binary names differ',
    binname String COMMENT 'The binary package name',
    binnames Array(String) COMMENT 'Every binary package built from this source',
    trackname String COMMENT 'The name this package is tracked under in repology_repo_versions',
    visiblename String COMMENT 'The name Repology shows for it',
    projectname_seed String COMMENT 'The name the ruleset started from, before merging and splitting',
    version String COMMENT 'The upstream version - the one to compare',
    origversion String COMMENT 'The version string the repository published, epoch and revision and all',
    rawversion String COMMENT 'What the parser read before normalisation',
    status LowCardinality(String) COMMENT 'newest, devel, unique, outdated, legacy, rolling, noscheme, incorrect, untrusted, ignored',
    flags Array(String) COMMENT 'Ruleset flags, decoded: ROLLING, SINK, LEGACY, VULNERABLE, P_IS_PATCH and the rest',
    shadow Bool COMMENT 'From a repository that does not make a project exist on its own',
    arch LowCardinality(String),
    maintainers Array(String) COMMENT 'The addresses the repository names - see the note on these in the README',
    category LowCardinality(String) COMMENT 'The repository own section - devel/libs, Development/Tools',
    summary String COMMENT 'The one-line description, as the repository wrote it',
    licenses Array(String) COMMENT 'The licence strings the repository published, unnormalised',
    cpe_vendor String COMMENT 'The Common Platform Enumeration identity, where one is known - this is what matches the CVE catalogue',
    cpe_product String,
    cpe_edition String,
    cpe_lang String,
    cpe_sw_edition String,
    cpe_target_sw String,
    cpe_target_hw String,
    cpe_other String,
    links Array(Tuple(type String, link_id UInt32, fragment String)) COMMENT 'Every URL this package carries, as a type and a reference into repology_links',
    package_id UInt32 COMMENT 'Identity within this snapshot only; joins to repology_problems',

    -- Full-text search over `summary`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(summary, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX summary_text(summary) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(summary)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (project, repo, visiblename, version)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
