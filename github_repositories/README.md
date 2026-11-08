# GitHub repository archives — the source trees themselves

A snapshot of the source code of every GitHub repository with at least 100 stars (according to the
`github_events` dataset): the zip archive of the default branch is stored in the bucket under
`raw/github_repositories/zip/<owner>@<repo>.zip`, and two tables record what was fetched and the full file
listing (path, size, modification time) of every archive. Useful for studying the shape of open source
projects; the archives themselves can be read with ClickHouse's `s3()`/`file()` functions and the `::` archive syntax.

- Source: https://codeload.github.com/<owner>/<repo>/zip/refs/heads/<branch>
- Raw archives at `raw/github_repositories/zip/`
- Updates: monthly (repositories that newly crossed the star threshold)
- Infrastructure: the populate script is a coordinator that launches fleets of spot instances (`lib/ec2.sh launch-fleet`),
  each fetching a random batch and terminating itself; workers write to the writer ClickHouse directly.

## Tables

| Table | Rows | Description |
|---|---|---|
| `github_repositories` | 500 k+ | One row per repository: default branch, fetch status, archive size, number of files |
| `github_repository_files` | 500 M+ | One row per file in every archive |

## Example queries

See [`queries/`](queries/).
