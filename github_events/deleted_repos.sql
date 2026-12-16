-- GitHub repositories whose events have been removed from github_events at their request.
--
-- An entry is an `owner/name` and removes every event whose `repo_name` is exactly that,
-- ignoring case as GitHub does. To remove all of an account's repositories, list the account in
-- [deleted_actors](../github_events/) instead.
--
-- The list lives in the repository, in github_events/deleted_repos.tsv, and is copied here by
-- the loaders; see deleted_actors for how it is enforced.
ATTACH TABLE datasets.deleted_repos UUID 'b96568a7-42e3-56c2-92ec-699983a00d93'
(
    name String
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
