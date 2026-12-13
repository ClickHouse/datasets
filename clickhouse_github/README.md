# ClickHouse on GitHub — every issue, pull request, review, comment, edit and reaction, as events

Everything that happens in the public repositories of the [ClickHouse](https://github.com/ClickHouse)
GitHub organization (about 400 of them), from the first issue to now: issues, pull requests and
discussions with their full text; every comment, review and review comment; **every revision of
every text**, with the text before and after; labels added *and removed*; assignments, review
requests, approvals and dismissals; merges, force pushes, commits, cross-references; reactions,
with who and when; releases, commit comments; and the public profiles of everyone involved.

It is kept as immutable events (`clickhouse_github_events`), and as the current state of each
thing (`clickhouse_github_issues`, `_comments`, `_reactions`, ...), which together are enough to
draw an issue or pull request page as GitHub does — see [queries/](queries/).

- Source: the [GitHub GraphQL API](https://docs.github.com/en/graphql), as a GitHub App installed on
  the organization, and the App's webhooks, received by a Cloudflare Worker ([worker/](worker/))
- Coverage: all public repositories of the organization, complete history; webhooks from the day
  the App was installed
- Updates: continuous — a daemon makes a pass every ten minutes
- License: public GitHub content, under [GitHub's terms](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service#5-license-grant-to-other-users);
  the text of each issue and comment belongs to its author

## Tables

| Table | One row per | Description |
|---|---|---|
| `clickhouse_github_events` | event | the log: what happened, when, by whom, with the text written (see below) |
| `clickhouse_github_issues` | issue, PR, discussion | current title, body, state, labels, assignees, milestone, branches, diff size |
| `clickhouse_github_comments` | comment | issue/PR comments, reviews, review comments with diff hunks, discussion comments, commit comments; `deleted` |
| `clickhouse_github_review_threads` | review conversation | file and line, resolved and by whom, outdated, the comments in it |
| `clickhouse_github_reactions` | reaction | who reacted with what to what, when; `removed` |
| `clickhouse_github_releases` | release | tag, notes, assets with download counts |
| `clickhouse_github_labels`, `_milestones`, `_repos` | label, milestone, repository | to draw labels in their colours, and the repositories |
| `clickhouse_github_users` | version of a profile | name, company, location, bio, website, social accounts, followers — everyone in the other tables |
| `clickhouse_github_webhooks` | webhook delivery | the raw payloads, byte for byte, as GitHub sent them |
| `clickhouse_github_threads` | read of a thread | the crawler's ledger: which threads were read when, and what was in them |
| `clickhouse_github_crawls` | crawler run | requests, GraphQL cost, failures |

The state tables are `ReplacingMergeTree`s keyed on GitHub's ids: read them with `FINAL`.

### Events

`clickhouse_github_events.type` is, for rows read from the API (`source = 'api'`):

- `opened` (issue, PR, discussion), `commented`, `reviewed`, `review_commented`, `commit_commented` —
  `body` is the text **as first written**;
- `edited` — one row per revision of any text (issue and PR descriptions, comments, reviews,
  review comments, discussions): `body` is the text after, `previous_body` before. Robots edit a
  lot: CI rewrites its report comment and PR descriptions dozens of times;
- every timeline event GitHub has, in snake case without "Event": `labeled`, `unlabeled`,
  `assigned`, `review_requested`, `review_dismissed` (the dismissed state in `state`, the message
  in `body`), `renamed_title` (`previous_title` → `title`), `closed` (reason in `state`), `merged`,
  `head_ref_force_pushed`, `cross_referenced` (`ref` is the other issue), `added_to_merge_queue`,
  `converted_to_draft`, `ready_for_review`, `deployed`, `sub_issue_added`, … about seventy kinds;
  `committed` is a commit of a pull request, its message in `body`;
- `reacted`, `released`, `forked`, `starred`, `answered` (discussions).

`event_id` is GitHub's own id of the item, so reading a thread again changes nothing.

Rows from webhooks (`source = 'webhook'`) are the deliveries the API cannot reproduce, named
`event.action`: `issue_comment.deleted` (with the deleted text), `star.deleted`, `push`,
`create`, `delete`, `pull_request_review_thread.resolved`, `workflow_run.completed`,
`check_suite.completed`, `discussion.labeled`, … Deliveries the API also has (a comment created, a
label added) are only in `clickhouse_github_webhooks`, so nothing is counted twice.

Rows from comparison (`source = 'reconcile'`): `comment_deleted` and `reaction_removed`, when a
complete re-read of a thread no longer has a comment or reaction it had before.

## How it is collected

**The crawler** (`collect.py`) reads the GraphQL API. Every scalar field of every type it reads is
selected — the fragments in `fragments.graphql` are generated from GitHub's published schema by
`gen_query.py`, because a timeline alone has some seventy item types. Under each issue it reads
the timeline, the edit history (`userContentEdits`: GitHub keeps every revision of every text in
full), the reactions, the reviews and their comments, and the review threads. It pages every one
of them as separate requests batched by node id, because GraphQL charges a nested connection by
its page size times its parents — the flat form costs a hundredth.

- `populate` backfills: each repository's issues, PRs and discussions, page by page, resumable at
  the page. ClickHouse/ClickHouse alone has ~140,000; at one request per busy pull request (a few
  seconds each) and three in flight, the backfill takes about two days.
- `update` is a daemon; every ten minutes it reads the threads the webhooks named, then
  everything organization-wide search finds updated since the last pass, then re-reads threads
  active in the last 30 days once a day (reactions have no webhook and do not change `updatedAt`),
  daily each repository's releases, labels, milestones and commit comments, and weekly a per-repository
  listing of the last eight days in case search missed something. Then the profiles not read for
  a week, and the deletion check.

**The webhooks** carry what the API forgets: a deleted comment is gone from the API, but its
`issue_comment.deleted` delivery has the text. The Cloudflare Worker verifies each delivery's
signature, drops anything about a private repository, and stores it as one object in a private R2
bucket; the daemon copies new objects into `clickhouse_github_webhooks` every pass. A writer that is
down loses nothing — the deliveries wait in the bucket.

## Setting it up

The crawler runs without the App, on a personal token from `GITHUB_TOKENS` (GraphQL has its own
5,000-point budget, apart from the REST budget the `github_events` firehose uses). The App gives it
a budget of its own and brings the webhooks. Steps, in order:

1. **R2 bucket** — private, not the public datasets bucket:
   `cd clickhouse_github/worker && npx wrangler r2 bucket create github-webhooks`.
   Create an R2 API token with read access to it, or let the existing `R2_ACCESS_KEY_ID` be used
   if its scope includes the bucket.
2. **Worker** — `npx wrangler deploy` prints its URL (`https://clickhouse-github-webhooks.<account>.workers.dev`,
   or bind a route). `curl` on it answers `ok`.
3. **GitHub App** — as an owner of the organization, either
   - `clickhouse_github/app/create.sh form <worker-url>`, open the `create-app.html` it writes,
     press the button, review, create; then `clickhouse_github/app/create.sh convert <code>` with the
     `code` from the address bar it lands on; or
   - by hand: Organization settings → Developer settings → GitHub Apps → New. Webhook URL: the
     Worker; secret: `openssl rand -hex 32`; permissions (all **read-only**) and events as listed
     in [app/manifest.json](app/manifest.json); "Only on this account". Then generate a private key.
4. **Secret** — `npx wrangler secret put WEBHOOK_SECRET` with the App's webhook secret.
5. **Install** the App on the organization, all repositories (the Worker and the crawler both
   keep to public ones; "only select repositories" works too, but new public repositories then
   have to be added by hand).
6. **config.env**:

       CLICKHOUSE_GITHUB_APP_ID=<id>
       CLICKHOUSE_GITHUB_APP_KEY=/home/ubuntu/.config/clickhouse_github/app.pem
       CLICKHOUSE_GITHUB_WEBHOOKS_URL=https://<account>.r2.cloudflarestorage.com/github-webhooks
       # if the R2 token for the bucket is not R2_ACCESS_KEY_ID:
       CLICKHOUSE_GITHUB_WEBHOOKS_KEY_ID=...
       CLICKHOUSE_GITHUB_WEBHOOKS_SECRET=...

   and add `clickhouse_github` to `DATASETS_CRON_DATASETS`, then `sudo lib/cron.sh install`.

Redeliver a few deliveries from the App's "Advanced" page to see them arrive in the bucket.

## What is not here

- **Private repositories**, and organization-level events (membership, teams): never stored.
- **Stargazers before the webhooks.** GitHub lists a repository's stargazers neither to the App
  (FORBIDDEN) nor to a personal token (the list comes back empty), so only the count
  (`stargazerCount`) is backfilled. Stars and unstars are recorded from the `star` webhook from
  installation on. For the same reason a user's organizations and an organization's member count
  are not collected.
- **Reactions removed before the first read**, comments deleted before it, and revisions deleted
  from an edit history: never seen. After the first read, removals are found by the next re-read,
  which for an inactive thread may be a while; webhooks catch comment deletions at once.
- **Team names** in review requests: reading them needs organization member permission, which the
  App does not ask for; the team's id is kept.
- **Projects (v2)** events and fields, which need a separate permission and are not part of the
  issue page.
- **Code**: commits are in pull requests' timelines (message, author, size); the repository's full
  history is the [clickhouse_git](../clickhouse_git/) dataset. CI runs are in the webhooks only.
