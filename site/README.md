# site — the website, served by ClickHouse itself

The project's website. There is **no backend other than ClickHouse**: every page is a SQL-defined
HTTP handler (`CREATE HANDLER`), every byte of content comes out of a table, and the browser talks
to the same server directly for everything else.

```
browser ──GET /datasets──────────▶ HANDLER site_index    ─▶ datasets.site_* + system.tables
        ──GET /dataset/cve───────▶ HANDLER site_dataset  ─▶ datasets.site_* + system.tables
        ──GET /static/play.js────▶ HANDLER site_play_js  ─▶ site.assets  (the Play UI itself)
        ──POST / (SQL)───────────▶ the plain HTTP interface  (running a query, sorting a result)
        ──GET /datasets/t.parquet▶ the file-like endpoint    (downloading a table)
```

## Tables

| Table | Rows | Description |
|---|---|---|
| `site_datasets` | 137 | One row per dataset: title, summary, README, tags, table list, cadence |
| `site_tables` | 764 | Every table, with the exact `ATTACH` that a reader would run |
| `site_queries` | 1,227 | Every example query, title and explanation split from its SQL |

The static files are **not** among them. They live in a server-local `site.assets` table that
`install-handlers.sh` fills from `site/static/`, for the same reason the handlers are local: a
change to the stylesheet or the front end is then an install, not a republish of 500 tables.

All of it is read out of this repository by `site/extract.py` — titles and prose from each
dataset's `README.md`, tables from its `*.sql`, cadence from its `update/run.sh` header, examples
from `queries/*.sql`. The only hand-written input is [`tags.tsv`](tags.tsv). Refill with:

```
lib/run.sh site populate      # reload the metadata from the repo (then publish)
site/install-handlers.sh      # (re)install the handlers AND the static files, no publish needed
```

Table sizes are recorded in `site_tables` *and* read live from `system.tables`, with the live
value preferred. The reader runs with `lazy_load_tables`, so `total_rows` is NULL for a table
nothing has touched yet - which is almost all of them on a fresh start - and the recorded figure
is what the page shows until the table is first read.

The **last update** comes from `datasets.table_stats`, which is not the site's: the writer
appends a snapshot of every table to it each hour (`lib/record-stats.sh`, from cron) and it is
published with the collection, beside `datasets.monitoring`. So the site needs nothing from the
writer but the bucket, and any reader can ask the same question the site does. A reader cannot
work it out for itself - `system.tables` has no data modification time, and `system.parts` has
one only for tables already loaded, moved by every merge and mutation. The writer's
`system.part_log` is the only thing that tells an insert from a rewrite; what the snapshot means
exactly is in [`infra/writer/table_stats.sql`](../infra/writer/table_stats.sql). A dataset's
last update is the newest of its tables'.

The same snapshot carries rows and bytes, and the pages prefer them to the copies in
`site_tables`, which are only as fresh as the last `site populate`. The live `system.tables`
figure still wins where the reader has one.

The **stars** - the ★ column on the list, sortable, and the count beside a dataset's name - are
collected on a private ClickHouse Cloud service (`LOGS_CH_*` in `config.env`, table
`default.stars`, one `uniqCombined` state per dataset). `lib/record-stars.sh` merges the states
there and appends the counts, daily from cron, to `datasets.dataset_stars`, published on the
same disk as `table_stats`; the pages read its latest snapshot, and every count links to the GitHub
repository. Only counts are copied, and only
for names that are datasets of the repository - see
[`infra/writer/dataset_stars.sql`](../infra/writer/dataset_stars.sql).

## Serving it

The handlers go on a server that has the published database attached — the read-only,
unauthenticated reader, not the writer:

```
infra/reader/run.sh                   start the reader (idempotent; --restart, --status)
SITE_URL=http://localhost:8223 site/install-handlers.sh
ssh -L 8223:localhost:8223 <host>     # then open http://localhost:8223/
```

Start the reader with that script and not by hand. It was being run from a shell until
2026-11-16, when a login on that session killed it: the website went down, the server's log
ended mid-sentence with no shutdown line, and nothing here said how to bring it back.
`infra/reader/run.sh` puts it in its own session, where a closing terminal cannot reach it. It
comes up in about a minute — `lazy_load_tables` means it listens before it has attached
everything, and the first request to a given dataset pays for that dataset's attach.

`install-handlers.sh` does two things: it uploads `site/static/*` into `site.assets` on that
server, and it installs the handlers. Both are local to the serving node, so neither needs a
publish — only a change to a dataset's README, queries or tags does.

### Serving it from a shared server

The reader treats an anonymous request as an administrator. A server such as play.clickhouse.com
does not: there it is a user with `readonly = 1`, and two things change.

- The installer has to say who it is: `SITE_USER=default` (and `SITE_PASSWORD`, if there is one).
- The handlers need a definer of their own: `SITE_DEFINER=datasets_site`. The visitor's
  `readonly = 1` carries over into the handler, so the settings a page uses must be
  `CHANGEABLE_IN_READONLY` for the definer. Otherwise every page answers `Cannot modify
  'http_response_headers' setting in readonly mode`.

```sql
CREATE USER IF NOT EXISTS datasets_site IDENTIFIED WITH no_password HOST NONE
SETTINGS http_response_headers CHANGEABLE_IN_READONLY,
         enable_http_compression CHANGEABLE_IN_READONLY,
         use_query_cache CHANGEABLE_IN_READONLY,
         query_cache_ttl CHANGEABLE_IN_READONLY,
         query_cache_system_table_handling CHANGEABLE_IN_READONLY;
GRANT SELECT ON site.* TO datasets_site;
GRANT SELECT ON datasets.* TO datasets_site;
GRANT SELECT ON system.tables TO datasets_site;
```

`HOST NONE` means nobody can log in as it.

`SITE_QUERY_USER` names the user the visitors' queries run as. On play.clickhouse.com it is `datasets`,
which is like `play` but reads only this database. It has a workload of its own, so the website and the
playground get equal shares of the CPU when the server is busy. The visitors' user needs
`GRANT SELECT ON datasets.*` as well, to run the example queries,
and `GRANT dictGet ON datasets.*` for those that use a dictionary.

```
SITE_USER=default SITE_DEFINER=datasets_site SITE_QUERY_USER=datasets SITE_URL=http://localhost:18123 site/install-handlers.sh
```

To attach the database there with a local filesystem cache in front of the bucket, use
[`infra/reader/attach-cached.sh`](../infra/reader/attach-cached.sh) instead of `ATTACH DATABASE`. It
runs on the server itself, and again after every publish that adds a table or changes a definition.

A table is loaded when a query first touches it, which takes seconds. To spare visitors that wait, run
[`infra/reader/prewarm.sh`](../infra/reader/prewarm.sh) after attaching, and after a restart of the
server: it reads a few rows of every table.

The query cache has to accept an entry of 16 MiB, as in
[`site-cache-and-log.yaml`](../infra/reader/config.d/site-cache-and-log.yaml): with the default of
1 MiB the list page is never cached.

### The list page at /

On a server with a name of its own for the site, `/` can serve the list itself. Rules in the configuration
file are checked before the handlers created with SQL, and only they can tell one host name from another
(`host`, since ClickHouse 27.1.1.1627), so it takes a rule there:

```yaml
http_handlers:
    rule_datasets_main_page:
        host: trillionrows.com, www.trillionrows.com
        url: '/'
        methods: GET, HEAD
        empty_query_string:
        handler:
            type: predefined_query_handler
            query: |
                SELECT body FROM site.index_page
                SETTINGS http_response_headers = {'Content-Type': 'text/html; charset=UTF-8'},
                         use_query_cache = 1, query_cache_ttl = 300
                FORMAT RawBLOB
    defaults:
```

It runs as the visitor, who needs `GRANT SELECT ON site.index_page` and nothing more: the view, created by
`install-handlers.sh`, runs as `SITE_DEFINER`. The settings have to be `CHANGEABLE_IN_READONLY` for the
visitor.

### "File ... does not exist" from the reader means restart it

A reader that has been up across a mutation can end up holding an object-key map that has moved
on. The symptom is a query that fails on a file rather than on a table:

```
Code: 107. DB::Exception: File store/ae0/<uuid>/all_1_1_1_168/cid.cmrk2 does not exist:
(while reading column cid) ... on disk __tmp_internal_... of type s3
```

`count()` still works, because it is answered from part metadata and never opens the file, so the
table looks healthy until someone selects a column. Seen on 2026-11-18 against
`pubchem_compounds`, two days after a MATERIALIZE INDEX rewrote its parts; in a browser it
arrives as nothing more useful than `TypeError: network error`.

It is not fixed by waiting. `old_parts_lifetime` and `empty_parts_lifetime` are both 86,400 on
the writer, so the parts themselves are kept well beyond any reader's refresh interval — the
stale thing is the reader's own map. `infra/reader/run.sh --restart` rebuilds every disk's
listing and clears it, in about a minute.

### A published SCHEMA change needs the reader re-attached

A reader picks up new *data* on its own: every table carries a
`refresh_parts_interval`, and re-listing the bucket is how it learns that a
publish replaced its parts. It does **not** pick up a new *definition* that way.
A table's columns are read when the database is attached, so a publish that adds
a column leaves every running reader still describing the old one — the column is
in the bucket and invisible.

```
DETACH DATABASE datasets;
ATTACH DATABASE datasets;      -- re-reads every table's metadata from db/
site/install-handlers.sh       -- the handlers probe for the new columns
```

This is why `install-handlers.sh` probes `system.columns` rather than assuming:
between a publish and a re-attach, the pages have to work against both schemas.

### Why the asset URLs carry a hash

The pages are not cached, but the files they pull are, hard — `/static/<hash>/play.js`, where the
hash covers the content of every file in `site.assets`. Without it, the two drift apart: a
browser holding yesterday's `play.js` runs it against today's `app.js`, and a function that moved
between them is simply missing. That is not hypothetical — it is how the list page came to render
no rows at all, on a cached `play.js` that predated an export it needed.

A path segment rather than `?v=`, because ClickHouse reads an unknown query-string parameter as a
setting and answers `UNKNOWN_SETTING`. Each asset handler's regexp ignores the segment. The hash
is of content only, so reinstalling unchanged files does not invalidate anyone's cache.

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

**`/datasets`** lists everything with its tags, rows, bytes, table count and last update
("5 h ago", the date past two months, the exact UTC time on hover; sortable, newest first). The search box
filters on name, title, tags *and the full README*, client-side, so it matches as you type. The
READMEs come from `/search.json`, which the page fetches once it has loaded: they are 1.6 MB, and
the page without them is 0.16 MB (42 KB compressed, in December 2026). Until they arrive the search
covers names, titles and tags. Where a term is found only in the body, the matching line is shown underneath. Tags are
clickable and combine.

**`/dataset/<name>`** shows when the dataset last changed beside its cadence ("updated every
hour · last 42 min ago", "static · loaded 56 days ago"), the tables with live sizes and their
own last updates, the `curl | sh` install line (`curl.exe | cmd` for a
browser on Windows), a
ready-to-paste `ATTACH` for the dataset and for the whole collection, the example queries, and
the README rendered as markdown.

- **view** on a table opens its `SELECT *` in an editor and runs it, with `LIMIT 1000`
  whatever the size of the table — the same thing an example query is, so it can be
  edited and re-run rather than being a result with no query behind it.
- **download** opens a format menu — Parquet, JSON lines + zstd and CSV + zstd first, then the
  rest. Each is a plain link to `/<db>/<table>.<format>`; ClickHouse answers with a
  `Content-Disposition`, so the browser saves it. Compression comes from the extension.
  A table over 1 GiB compressed gets a modal instead of the menu: install ClickHouse, start a
  server, attach the table (or the dataset, or the collection), and export it with
  `clickhouse client ... INTO OUTFILE` in the format of your choice — a single browser request
  for that much data runs for a long time and cannot be resumed.
  On a server that limits the result of a query (`max_result_rows`, `max_result_bytes`), so does
  a table that would not fit, because its download would break off in the middle of the file.
- **download** on a query's result works as Play's does: pick a format (JSON lines by default,
  or any format by name) and the query is sent again with `default_format` and a
  `Content-Disposition`. It carries the reader's sort and filters but not the page, so the file is
  the whole result. The form goes into a hidden frame, so a query that fails is reported in an
  alert instead of replacing the page with the error text.
- The **external-link icon** beside `run`, on an example and on a table's `view`, opens the query as
  it is in the editor, edits included, on play.clickhouse.com in a new tab. It does not run it.
- Every example query is syntax-highlighted, editable in place, and runs against the same server.

Results are requested as `JSONStringsEachRowWithProgress`, the format Play's own result element
reads: every value arrives as a string (so a `UInt64` past 2^53 survives), the column types come
with the header, and progress packets stream in-band. The result is bounded by its container
rather than by the page — the same `--result-*` variables Play's notebook mode sets — so a wide
result scrolls inside itself instead of stretching the page sideways.

### Charts

An example whose result is a time series, or a histogram, longer than a page of the table ends
in `FORMAT Chart` (ClickHouse 26.12 builds from 2026-12 on). Over HTTP the format writes an SVG,
which the page shows at the full width of the result: it asks for `chart_image_width` equal to
that width, as Play does, and tells an image from text by `X-ClickHouse-Format-Content-Type`
(with `chart_output = 'unicode'` the same format writes text). In `clickhouse client` the same
query draws the chart in the terminal.

The roles of the columns are chosen by the format, and a query names them when the choice would
be wrong - the time column not first, a percentage beside a count:

```sql
GROUP BY station, year ORDER BY station, year
FORMAT Chart
SETTINGS chart_x = 'year', chart_y = 'pct_australian', chart_series = 'station';
```

**The `chart_*` settings go after `FORMAT Chart`, never before it.** `lib/check-queries.sh` runs
the examples through `EXPLAIN` on the writer, whose binary is older and rejects the settings as
unknown; it strips `FORMAT` and everything after it. Every string column becomes the series, so
a formatted size (`formatReadableSize`) next to the data has to be a number instead. A text bar
made with `bar()` is what the format replaces, so it is dropped from a converted query.

The reader runs its own binary, `/usr/local/bin/clickhouse-reader`, a build new enough for the
format; `infra/reader/run.sh` and `lib/verify.sh` use it when it is there.

Row counts are shown in full, with the digit groups separated by an empty element rather than by
a thin space, which is how the Web UI does it: the text stays a single run of digits, so copying
a cell yields the digits alone.

Everything the pages run sets `use_query_cache = 1`, so the second visitor to a page gets the
example answers without touching the data.

## Search engines and link previews

The same pages are served under several names (trillionrows.com, datasets.select, everything.select,
play.clickhouse.com), so each names one address as its own: `<link rel="canonical">`, `og:url` and
the sitemap all say `https://trillionrows.com`, whichever name was requested. `SITE_CANONICAL` in the
environment of `install-handlers.sh` changes it.

| | |
|---|---|
| `<head>` of both pages | description, canonical address, Open Graph and Twitter tags, `theme-color` |
| JSON-LD, `/datasets` | `WebSite` and `DataCatalog` |
| JSON-LD, `/dataset/<name>` | `Dataset`, which is what Google Dataset Search indexes, and `BreadcrumbList` |
| `/og/<name>.png` | the 1200x630 preview card; `/og/index.png` for the list, and for a dataset with no card yet |
| `/robots.txt` | keeps crawlers from `/datasets/<table>.<format>`, which is a whole table, and from running queries |
| `/sitemap.xml` | every listed dataset, with the day its data last changed |
| `/llms.txt` | the list in markdown, and how to attach it, for language models |

- **The text is in the HTML as well as in the data.** The scripts draw the pages, but a crawler may
  run none. The list has a row per dataset ahead of the data, and a dataset's page has its README in a
  `<noscript>`. Googlebot reads the first 2 MB of a page, which is one more reason for the list
  not to carry the READMEs.
- **The cards are drawn by the installer** ([`cards.py`](cards.py), which needs Pillow), from
  `site.listing` and the first suitable figure of the dataset's README. A new dataset has its own card
  after the next install. They are in a table of their own, `site.cards`, because their figures change
  with every install and would change the hash in the asset URLs.
- **The license is not annotated**: it is prose in the READMEs, and a wrong one is worse than none.
- **A link with a tracking parameter does not open.** Facebook adds `?fbclid=`, ChatGPT
  `?utm_source=`, and ClickHouse takes a parameter it does not know for a setting and answers with an
  error. Nothing here can change that: `CREATE HANDLER` has no option for it, and the filters in the
  configuration file ignore the query string. It needs a change in ClickHouse.

## Narrow screens

The end of `style.css` narrows the pages in three steps: tighter cells and no "uncompressed" column
in the list below 1180 pixels, both tables stacked below 900 (the name on its own line, the figures
in a row under it, on the same grid as the header, which still sorts), and smaller details below 600.
Fields are 16 pixels on a touch screen, because iOS zooms in on anything smaller.

The page itself must never scroll sideways: a phone lays the whole page out at the width of its
widest element and zooms out. Anything wide - a result, a README's table, a code block - scrolls
inside itself. To check a change, compare `document.documentElement.scrollWidth` with `clientWidth`
at a width of 360. Both stacked tables address their columns by position (`:nth-child`), so a new
column needs a look at those rules.

## The typeface

**Ioskeley Mono**, self-hosted: four faces — regular, italic, bold, bold italic — 408 KB of
woff2 under the [SIL Open Font License 1.1](static/IoskeleyMono-LICENSE.txt), which is served
beside them because the license asks for it to travel with the font. It is an
[Iosevka configuration](https://github.com/ahatem/IoskeleyMono) built to mimic Berkeley Mono.

Before this the stylesheet asked for `"IBM Plex Mono", "Liberation Mono", Hack, monospace` and
shipped none of them, so what a visitor saw was whichever they happened to have installed and
for most people that was the browser's default. The site is now the same for everyone.

Two things to know if it is ever changed:

- **The `@font-face` urls are relative.** A relative `url()` resolves against the stylesheet's
  own address, and the stylesheet is served from `/static/<hash>/style.css`, so the fonts come
  from the same versioned, immutable prefix with nothing substituted into the file — which the
  CSS handler does not do anyway, unlike the page handlers.
- **One name, `--mono`, covers the Play components too.** They declare `DejaVu Sans Mono`
  inside their shadow roots, but a shadow root inherits `font-family` from its host, so naming
  it on the host carries the typeface in without touching the generated `play.css`.

Adding any static file also means adding a handler, **and a matching `DROP HANDLER IF EXISTS`
at the top of `handlers/site.sql`** — without it the next `install-handlers.sh` fails with
`HANDLER_ALREADY_EXISTS` and every handler after the failure is left uninstalled. The favicon
went in without its drops and broke reinstallation until the fonts were added.

## Writing a query's note

The leading comment block of a `queries/*.sql` file is the documentation: its first sentence
becomes the title and the paragraphs after the first blank `--` become the note. They are
rendered as markdown, so **prose that opens a line with a number and a full stop becomes an
ordered list** - markdown's own rule, and the renderer is right to apply it. lichess's
`02_the_first_move.sql` began "1. e4 outnumbers 1. d4" and came out as a one-item numbered
list with the `1.` eaten and a list's margins around it. Chess moves, version numbers and
numbered citations all trip it. Put something ahead of the number, or escape it as `1\.`.

## The front end

Two files, and the division between them is the point.

**`static/play.js` and `static/play.css` are the ClickHouse Play UI's own code**, sliced out of
the server's `/play` by [`extract-play.py`](extract-play.py). The query editor and the result
table here are not an imitation of Play's; they are Play's:

- `<query-result>` - the whole result component, with its shadow DOM: row numbers, type hints on
  hover, pinned columns, per-column colour modes, cell selection and JSON pretty-printing, the
  transpose of a single-row result, charts, server logs and live profile-event metrics.
- `<query-progress>` - the progress line, with the read/elapsed counters and the resource meters.
- The **real ClickHouse SQL lexer**, compiled to WebAssembly and embedded in `/play` as base64,
  with the token-to-class mapping that mirrors `highlightWithLexer` in
  `src/Client/ClientBaseHelpers.cpp`. So `sum/*c*/(x)` is highlighted as a function call here too,
  and the rainbow brackets, the matched-pair emphasis and the digit-group underlines are the
  same code that draws them in Play.

Sorting, filtering and paging a result are **server-side**: the components re-run the query with
the `order` / `filter` / `limit` + `page` query-construction settings, which the server
materializes by wrapping the query as a derived table. Sorting a billion-row result sorts a
billion rows, not the hundred on screen.

The few places where those components call back into the Play *application* - tab bookkeeping,
URL persistence, "re-run this cell" - are not extracted; the extractor emits shims for them
against a small host interface that `app.js` fills in.

**`static/app.js` is this site's own**: the dataset list, the markdown renderer, the download
menus, the theme switcher, and the glue that drives `<query-result>` from a `fetch`. The markdown
renderer is a tokenizer rather than a chain of regex replaces, because these READMEs are full of
pipes inside code spans and keywords inside strings, which a replace-based version corrupts.

### Re-vendoring Play

`vendor/play.html` is a verbatim copy of the server's `/play`. For now it is ahead of it
by one change, the progress line on narrow screens, sent to ClickHouse at the same time: before
taking a newer copy, check that it has `flex-wrap` in the `#progress` rule. To move to a newer one:

```
curl -s https://play.clickhouse.com/play > site/vendor/play.html
PLAY_VERSION=$(curl -s 'https://play.clickhouse.com/?user=play&query=SELECT+version()') site/extract-play.py
site/install-handlers.sh
```

Take it from play.clickhouse.com and not from the reader, whose binary may be older. The picture of
`FORMAT Chart` is interactive - a balloon with the values under the pointer, and a legend that hides
and shows a series on a click - only when the server that draws it is as new as this `play.html`:
the page builds the SVG out of its own elements if it knows everything in it. From an older server
(26.12.1.2585, for one) the chart is shown as a plain image, without the interactions.

The extractor works by marker and by transitive closure, not by line number: it takes the span
from `freshResourceState` to the `customElements.define` of `query-result`, adds the lexer and
the highlighter as named seeds, and then pulls in every top-level definition those reach for
until the set closes. So an upstream change that moves code around is a re-run rather than a
merge. It will tell you if a seed has disappeared.
