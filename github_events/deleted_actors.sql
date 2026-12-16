-- GitHub accounts whose events have been removed from github_events at their request.
--
-- An entry removes every event where the account is the actor (`actor_login`) or the member
-- added or removed (`member_login`), and every event in a repository the account owns -
-- `repo_name` starting with `<login>/`. Matching ignores case, as GitHub logins do.
--
-- The list lives in the repository, in github_events/deleted_actors.tsv, and is copied here by
-- the loaders. Every insert into github_events - the hourly archive, the monthly backfill and
-- the firehose collector - reads this table and drops matching events, so a new entry stops
-- new data at once; `github_events/purge` removes what was already loaded, and the monitor
-- fails while any matching row remains.
ATTACH TABLE datasets.deleted_actors UUID 'd11b45c4-3c54-5707-8469-8e2c2957d801'
(
    login String
)
ENGINE = MergeTree
ORDER BY login
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
