# ClickHouse git history — every commit, changed file and changed line in the repository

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
| `clickhouse_files` | 55 M | Per-file lines/code/comments/complexity for every day since 2008 |
| `clickhouse_pr_file_changes` | 1 M | Files changed by every pull request - open, merged and closed - with lines added and deleted, and whether a file is code, test, docs, CI or contrib |

## Pull request diffs

`clickhouse_pr_file_changes` is the "Files changed" tab of every pull request, computed with git
from `refs/pull/<number>/head`: the diff from the merge base of the pull request's base and its
head. For a merged pull request the base is the first parent of its merge commit, for any other the
tip of its base branch - master, or a release branch for a backport - as `clickhouse_github_issues`
records them. The other tables here hold only what reached master; this one holds pull requests
that are still open or were closed unmerged, and the change a pull request made as one diff rather
than as its commits. Join `clickhouse_github_issues` (`repo = 'ClickHouse/ClickHouse'`) on `number`
for title, state and author, and on `head_sha` as well to keep only pull requests whose head the
crawl and the diff agree on.

`kind` sorts the paths (first match): `ci` - `ci/`, `.github/`, `docker/`, `packages/`,
`tests/ci/`; `test` - `tests/`, any `tests` or `test` directory (`src/*/tests` holds the gtest unit
tests), `gtest_*` files; `docs` - `docs/` and `.md` files; `contrib` - `contrib/` (a submodule bump
counts one line each way) and `.gitmodules`; `code` - everything else.

The line counts agree with GitHub's own totals for 99.7% of pull requests whose head both have.
A pull request with an empty diff has no rows, and so do about 8,400 of the robot's cherry-pick
pull requests into `backport/X.Y/<n>` branches: those branches are deleted once the backport is
merged, and GitHub no longer has the base commits. The backport pull request into `X.Y` carries
the same change.

The update fetches the heads of all pull requests and diffs again only those whose head, merge
commit or base branch changed.

## "As of this day" means what master pointed at

A snapshot is the tree of one commit, and choosing that commit is less obvious than it looks. Asking
git for the newest commit dated before a day searches every commit reachable from master, branch
commits included, and takes them at their word - so one contributor's wrong clock picks a tree from
another year. ClickHouse has exactly one such commit: `f5bce0b6c34`, dated 2025-08-27, descends from
the February 2026 commit that added `AI_POLICY.md` and carries a mid-2026 tree. It used to be the
snapshot for 2025-08-27, 6,000 files too large for its date.

Snapshots now follow the first-parent chain - the sequence of states master actually took - with a
running maximum over its dates, so a backdated commit on a branch cannot be chosen. Changing the
rule moved 935 of the 6,473 days by more than a hundred files; those were recomputed on 2026-09-22,
and the days before and after a given one now differ by tens of files rather than thousands.

## Example queries

See [`queries/`](queries/).
