-- The 2.27 million projects: one row for each distinct piece of software Repology has decided
-- exists, with the count of repositories carrying it.
--
-- A project is not a package. It is the equivalence class that the ruleset builds over package
-- names, and its name is a slug - lower case, with a language prefix where the name would
-- otherwise collide: `python:requests`, `perl:dbi`, `rust:serde`, and plain `firefox` for
-- things that are just themselves.
--
-- Most of these projects are in exactly one repository. 1.4 million of them come from PyPI,
-- CPAN, crates.io, RubyGems and the other language indexes, each of which contributes hundreds
-- of thousands of names that no operating system has ever packaged. `num_families` is the
-- number to filter on: it counts repository families rather than repositories, so Debian,
-- Ubuntu, Raspbian and Devuan carrying the same thing counts once.
--
-- `orphaned_at` is set when the last repository dropped the project; the row is kept, with its
-- history, for a couple of years afterwards. A live project has it NULL - 1,465,898 of the
-- 2,267,802 do.
--
-- `first_seen` has a floor at 2018-03-01 14:40:52, which is when Repology started recording
-- it. 340,350 projects carry exactly that timestamp and all it means is "already there". Every
-- project old enough to be interesting is in that group, so first_seen is a question about new
-- projects, not about old ones.
ATTACH TABLE datasets.repology_projects UUID '59280eb2-f171-5b57-9b02-d2651f1d9360'
(
    project String COMMENT 'The slug: firefox, python:requests, perl:dbi',
    num_repos UInt16 COMMENT 'Repositories carrying it now',
    num_repos_nonshadow UInt16 COMMENT 'Of those, the ones that make the project exist on their own',
    num_families UInt16 COMMENT 'Repository families carrying it - the figure to rank by',
    num_repos_newest UInt16 COMMENT 'Repositories that have the newest version',
    num_families_newest UInt16,
    has_related Bool COMMENT 'Repology found other projects sharing a homepage or download URL with this one',
    has_cves Bool COMMENT 'The CVE catalogue names a CPE that matches this project',
    num_updates UInt32 COMMENT 'How many times the newest version has changed since Repology first saw it',
    num_reports UInt32 COMMENT 'Reports filed by users about the project being wrongly merged or split',
    first_seen DateTime('UTC') COMMENT 'When Repology first saw the project in any repository',
    orphaned_at Nullable(DateTime('UTC')) COMMENT 'When the last repository dropped it; NULL while it is still packaged somewhere'
)
ENGINE = MergeTree
ORDER BY project
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
