-- The 670 repositories, with every counter Repology keeps for each of them.
--
-- This is the table behind repology.org/repositories, and the one to start from: it says what
-- is tracked, how big each one is, and how much of each one is up to date. `state` is `active`
-- for a repository being fetched now, `legacy` for one that has been dropped (an end-of-life
-- release, a distribution that stopped), `new` for one just added.
--
-- The honest way to rank distributions by freshness is
-- `num_projects_newest / num_projects_comparable`, not `/ num_projects`: `comparable` is the
-- count of projects whose version could be compared with somebody else's at all, and it leaves
-- out the ones that are unique to this repository, rolling, or have no version scheme. Ranking
-- on the raw total rewards a repository for carrying software nobody else has.
--
-- `family` groups repositories that share an archive: all the Debian and Ubuntu releases are
-- `debuntu`, all the Arch derivatives `arch`. Counting families rather than repositories is how
-- Repology avoids letting one distribution's twelve supported releases outvote everybody else.
--
-- `metadata` is the repository's whole definition out of repology-rules - the fetcher class,
-- the source URLs, the subrepositories, the link templates. It is JSON and it is the record of
-- where each of these numbers actually came from.
ATTACH TABLE datasets.repology_repositories UUID '2b5ea120-c36f-58a2-ac5e-e28d7eaeefd8'
(
    repo String COMMENT 'The short name used everywhere else: debian_13, freebsd, nix_unstable',
    sortname String COMMENT 'The name to sort by, which puts a distribution releases in order',
    description String COMMENT 'The human name: "Debian 13", "FreeBSD Ports"',
    state LowCardinality(String) COMMENT 'active, legacy (dropped or end-of-life), new, readded',
    family LowCardinality(String) COMMENT 'The archive it descends from - debuntu, arch, centos, gentoo',
    type LowCardinality(String) COMMENT 'repository, modules (a language index), or site',
    color String COMMENT 'The brand colour Repology draws it in, as RRGGBB',
    shadow Bool COMMENT 'Does not make a project exist on its own',
    ruleset Array(String) COMMENT 'Which rule groups apply when normalising its names',
    num_packages UInt32,
    num_packages_newest UInt32,
    num_packages_outdated UInt32,
    num_packages_ignored UInt32,
    num_packages_unique UInt32,
    num_packages_devel UInt32,
    num_packages_legacy UInt32,
    num_packages_incorrect UInt32,
    num_packages_untrusted UInt32,
    num_packages_noscheme UInt32,
    num_packages_rolling UInt32,
    num_packages_vulnerable UInt32,
    num_projects UInt32 COMMENT 'Distinct projects, which is fewer than packages wherever one source builds many binaries',
    num_projects_unique UInt32 COMMENT 'Projects no other repository family has',
    num_projects_newest UInt32,
    num_projects_outdated UInt32,
    num_projects_comparable UInt32 COMMENT 'Projects whose version could be compared at all - the right denominator for a freshness ratio',
    num_projects_problematic UInt32,
    num_projects_vulnerable UInt32,
    num_problems UInt32 COMMENT 'Rows in repology_problems for this repository',
    num_maintainers UInt32,
    incomplete Bool COMMENT 'Repology knows it is not getting the whole repository',
    first_seen DateTime('UTC'),
    last_seen DateTime('UTC') COMMENT 'The last update in which the repository was still there',
    last_fetched Nullable(DateTime('UTC')),
    last_parsed Nullable(DateTime('UTC')),
    last_updated Nullable(DateTime('UTC')),
    used_package_fields Array(String) COMMENT 'Which package fields this source actually supplies - a repository with no maintainers field will never appear in repology_maintainers',
    used_package_link_types Array(String) COMMENT 'Which kinds of URL it supplies, decoded',
    metadata String COMMENT 'The full repository definition from repology-rules, as JSON: fetcher, parser, source URLs'
)
ENGINE = MergeTree
ORDER BY repo
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
