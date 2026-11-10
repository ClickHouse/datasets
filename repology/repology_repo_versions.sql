-- What version of what, in which repository, between which dates: 29.4 million rows, and the
-- only place in the collection that can answer "which Debian release first shipped nginx 1.24".
--
-- A row is one (repository, trackname, version) with the interval it was current. `trackname`
-- is the repository's own name for the thing - `repology_packages.trackname` is the same
-- string - which is deliberately not the Repology project name: this table records what a
-- repository did, in that repository's own vocabulary, and survives the ruleset changing its
-- mind about which project a package belongs to.
--
-- `end_ts` NULL means it is the version carried now. `refcount` is how many packages reference
-- the track today, so a row with `refcount = 0` and `end_ts` set is history.
--
-- History starts on 2020-02-13 and a `start_ts` of that date means "already there when
-- Repology started keeping this table", not "released that day".
--
-- `statuses` and `flags` are the union over the version's life: every verdict Repology ever
-- reached about it, and every ruleset flag that was ever applied. A version that appears with
-- `['newest','outdated']` was current and then was overtaken, which is the ordinary case; one
-- that is only ever `['outdated']` arrived already behind.
ATTACH TABLE datasets.repology_repo_versions UUID '9c902545-f723-5de1-8a11-39613a0628f1'
(
    repo LowCardinality(String),
    trackname String COMMENT 'The repository own name for the package, matching repology_packages.trackname',
    version String,
    start_ts DateTime('UTC') COMMENT 'When this repository started carrying this version',
    end_ts Nullable(DateTime('UTC')) COMMENT 'When it stopped; NULL for the version it carries now',
    refcount UInt16 COMMENT 'Packages referencing the track today',
    statuses Array(String) COMMENT 'Every status this version was ever given, unioned over its life',
    flags Array(String) COMMENT 'Every ruleset flag ever applied to it'
)
ENGINE = MergeTree
ORDER BY (repo, trackname, start_ts)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
