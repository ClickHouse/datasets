# ClickHouse git history

The complete history of the [ClickHouse repository](https://github.com/ClickHouse/ClickHouse) as produced
by the `clickhouse-git-import` tool: commits, changed files per commit, and every changed line with a link
to its previous change (blame-like data). Plus daily snapshots of per-file code statistics (scc) since 2008.

- Source: `git clone https://github.com/ClickHouse/ClickHouse` + `clickhouse git-import`, `scc`
- Updates: daily (the git-import tables are rebuilt; a new day of file statistics is appended)
- Guide with many queries: https://clickhouse.com/docs/getting-started/example-datasets/github

## Tables

| Table | Rows | Description |
|---|---|---|
| `clickhouse_commits` | 300 k | Commits with statistics |
| `clickhouse_file_changes` | 2 M | Files changed in every commit |
| `clickhouse_line_changes` | 20 M | Every changed line in every commit |
| `clickhouse_files` | 300 M | Per-file lines/code/comments/complexity for every day since 2008 |

## Example queries

See [`queries/`](queries/).
