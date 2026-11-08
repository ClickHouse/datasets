# GitHub repository and user metadata — REST API snapshots of the public graph

Daily snapshots from the GitHub REST API of the repositories that received stars the day before and of the
users who were active the day before (according to the `github_events` dataset): star and fork counts,
language, topics, license, followers, company, location. Over time this gives star histories and profile
changes for the active part of GitHub.

- Source: https://api.github.com/repos/{owner}/{repo} and https://api.github.com/users/{login} (requires tokens: `GITHUB_TOKENS` in config.env)
- Updates: daily

## Tables

| Table | Rows | Description |
|---|---|---|
| `github_repos` | growing | One row per repository per day it was starred |
| `github_users` | growing | One row per active user per day |

## Example queries

See [`queries/`](queries/).
