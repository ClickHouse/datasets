# site — the website, served by ClickHouse itself

The project's website. There is **no backend other than ClickHouse**: every page is a SQL-defined
HTTP handler (`CREATE HANDLER`), every byte of content comes out of a table, and the browser talks
to the same server directly for everything else.

```
browser ──GET /datasets─────────▶ CREATE HANDLER site_index    ─▶ datasets.site_* + system.tables
        ──GET /dataset/cve─────▶ CREATE HANDLER site_dataset  ─▶ datasets.site_* + system.tables
        ──POST / (SQL)─────────▶ the plain HTTP interface      (running an example query)
        ──GET /datasets/t.parquet▶ the file-like endpoint       (downloading a table)
```

## Tables

| Table | Rows | Description |
|---|---|---|
| `site_datasets` | 137 | One row per dataset: title, summary, README, tags, table list, cadence |
| `site_tables` | 514 | Every table, with the exact `ATTACH` that a reader would run |
| `site_queries` | 1,227 | Every example query, title and explanation split from its SQL |
| `site_assets` | 4 | The stylesheet, the script and the two HTML templates |

All of it is read out of this repository by `site/extract.py` — titles and prose from each
dataset's `README.md`, tables from its `*.sql`, cadence from its `update/run.sh` header, examples
from `queries/*.sql`. The only hand-written input is [`tags.tsv`](tags.tsv). Refill with:

```
lib/run.sh site populate      # reload the metadata from the repo
site/install-handlers.sh      # (re)install the handlers on the serving node
```

Sizes are deliberately **not** stored. They change every hour, so the pages read `total_rows` and
`total_bytes` live from `system.tables` and a stale copy can never be served.

## Serving it

The handlers go on a server that has the published database attached — the read-only,
unauthenticated reader, not the writer:

```
SITE_URL=http://localhost:8223 site/install-handlers.sh
ssh -L 8223:localhost:8223 <host>     # then open http://localhost:8223/
```

Handlers are server-local objects rather than data, so they are not published to R2 with the
datasets; the serving node installs them once.

### Why `/` is a redirect

The list page is at `/datasets`, and `/` is a 302 to it, configured in the reader's
`config.d/site.xml`. That is the one thing that could not be done in SQL:

- Config-file handlers are matched **before** SQL-defined ones.
- ClickHouse's built-in set claims `/` for the health check that answers `Ok.`, so a
  `CREATE HANDLER` on `/` is never reached.
- The built-ins cannot be subtracted from. `<defaults/>` is all or nothing, and spelling them out
  by hand loses the file-like `/<db>/<table>.<format>` endpoint that the download menu depends on.

So the config contains exactly one rule — a redirect — and everything with content in it stays in
SQL. The rule carries `<empty_query_string/>`, without which it would also claim `/?query=...`
and every GET query on that server would get the website instead of an answer.

## What the pages do

**`/datasets`** lists everything with its tags, rows, bytes and table count. The search box
filters on name, title, tags *and the full README*, client-side over an index embedded in the
page — 137 datasets is a few hundred kilobytes, so it needs no round trip and matches as you
type. Where a term is found only in the body, the matching line is shown underneath. Tags are
clickable and combine.

**`/dataset/<name>`** shows the tables with live sizes, the `curl | sh` install line, a
ready-to-paste `ATTACH` for the dataset and for the whole collection, the example queries, and
the README rendered as markdown.

- **view** on a table runs `SELECT * ... LIMIT 100` and renders it inline.
- **download** opens a format menu — Parquet, JSON lines + zstd and CSV + zstd first, then the
  rest. Each is a plain link to `/<db>/<table>.<format>`; ClickHouse answers with a
  `Content-Disposition`, so the browser saves it. Compression comes from the extension.
- Every example query is syntax-highlighted, editable in place, and runs against the same server.

Results use `JSONCompact`, which carries column types alongside the rows — that is what lets the
table right-align numbers and show the type on hover, as the Play UI does.

Everything the pages run sets `use_query_cache = 1`, so the second visitor to a page gets the
example answers without touching the data.

## The front end

`static/app.js` is dependency-free and about 250 lines: a markdown renderer, a SQL highlighter, a
result table and the query call. Both the highlighter and the markdown renderer are written as
tokenizers rather than chains of regex replaces, because these READMEs and queries are full of
keywords inside strings and pipes inside code spans, and a replace-based version corrupts them.
