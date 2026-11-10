-- The 26.7 million events in the lives of projects: appeared, changed version, gained or lost
-- a repository, disappeared.
--
-- This is the stream behind every "history" tab on repology.org, and it is what the two
-- summary tables are derived from. The payload is JSON because its shape depends on the type:
--
--   history_start   the first time anything packaged this project
--                   {all_repos, newest_repos, newest_versions} - or devel_ in place of newest_
--   version_update  a new newest version appeared
--                   {branch, repos, versions} and, where it was late, {lag} in seconds
--   repos_update    repositories picked it up or dropped it
--                   {repos_added, repos_removed}
--   catch_up        a repository that was behind caught up: {branch, repos, lag}
--   history_end     the last repository dropped it: {last_repos}
--
-- `branch` is `newest` or `devel`. `lag` is how long a repository took to catch up, in
-- seconds, and is the measure behind "how quickly does this distribution follow upstream".
--
-- Extract with the JSON functions: `JSONExtract(data, 'repos', 'Array(String)')`,
-- `JSONExtractUInt(data, 'lag')`.
--
-- The stream starts on 2018-04-06. A `history_start` dated then is Repology starting to
-- record, not the project appearing.
ATTACH TABLE datasets.repology_project_events UUID '51ed1974-b9cc-539b-9e9c-7cfe25a1a206'
(
    project String,
    ts DateTime('UTC'),
    type LowCardinality(String) COMMENT 'history_start, version_update, repos_update, catch_up, history_end',
    data String COMMENT 'JSON; the keys depend on type'
)
ENGINE = MergeTree
ORDER BY (project, ts)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
