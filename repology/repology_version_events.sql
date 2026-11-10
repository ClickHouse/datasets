-- The release calendar: 2.3 million moments at which a new version of some piece of free
-- software appeared in a package repository for the first time.
--
-- One row is "the newest known version of `project` became `versions`, first seen in `repos`".
-- `old_versions` is what it replaced. `spread` is how many repository families had the version
-- at the moment it was recorded, which separates a release that half the world picked up at
-- once from one that a single overlay noticed.
--
-- `type` is `newest_update` for the stable branch and `devel_update` for a development one;
-- a project with both produces both.
--
-- Ordered by time, because the interesting questions are about the aggregate: how many
-- releases a day the free software world produces, whether that number is growing, and which
-- day of the week it dips. About 1,900 a day over the last year; growing, from 406,564 events
-- in 2022 to 614,072 in the first ten months of 2026; and the quiet day is Saturday, at 11.1%
-- of the week against 15.6% on Tuesday - a smaller dip than a human release schedule would
-- produce, because much of what is counted is an index noticing a release rather than a
-- person making one.
--
-- The series starts on 2022-03-18. Repology rebuilt this table then and did not backfill it;
-- `repology_project_events` reaches back to 2018 and `repology_repository_history` to 2017.
--
-- This is a Repology observation, not an upstream announcement. The timestamp is when a
-- repository was first seen shipping the version, which trails the actual release by anything
-- from an hour to a month depending on who packages the project.
ATTACH TABLE datasets.repology_version_events UUID 'c52880e7-7461-52ec-bfb7-f3e96d1bedf8'
(
    ts DateTime('UTC') COMMENT 'When Repology first saw the version, not when upstream released it',
    project String,
    type LowCardinality(String) COMMENT 'newest_update or devel_update',
    spread UInt16 COMMENT 'Repository families that had the version at that moment',
    versions Array(String) COMMENT 'The new version, or versions where several are equally new',
    old_versions Array(String) COMMENT 'What it replaced',
    repos Array(String) COMMENT 'The repositories it was first seen in'
)
ENGINE = MergeTree
ORDER BY (ts, project)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
