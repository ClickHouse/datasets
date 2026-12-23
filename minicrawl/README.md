# Mini-crawl of the top million websites — the front page of each, fetched every day

Every day, the front page of each of the one million most popular websites (from the Tranco list) is fetched
with `curl`, and the verbose transcript (DNS, TLS handshake, certificate, headers, redirects) and the HTML are
parsed into 120+ typed columns: server software, TLS version and cipher, certificate issuer, HTTP version and
headers, HSTS/CSP, redirects, doctype, charset, language, generator, linked scripts/styles/images and their
domains, the page text, and the HTML itself. A longitudinal record of the web since June 2024.

- Source: the sites themselves (HTTP GET of `http://<domain>/`, following redirects, 10 s timeout). The crawl
  runs on a ClickHouse Cloud service, and this dataset is copied from it.
- Updates: daily, a day once it is two days old (the crawl of a day takes most of it).
- Gaps: the crawl stopped from 2025-10-14 to 2025-11-30 and from 2026-05-13 to 2026-11-19, and some days are
  partial. Those are absences at the source, not here.

## Tables

| Table | Rows | Description |
|---|---|---|
| `minicrawl` | 614 M | One row per site per day (see the table definition for all columns) |

`log` is the curl transcript, `converted_content` the HTML re-encoded to UTF-8 from the charset the server
declared, and `text` the visible text extracted from it. There is one row per site per day: on the days in
June 2024 and September 2025 when the crawler ran twice, the later crawl is kept.

## Full-text search

`text` and `converted_content` carry case-insensitive text indexes (tokens of letters and digits, lowercased),
so a word search over the whole history reads only the pages that contain it:

```sql
SELECT date, domain, title FROM minicrawl WHERE hasToken(converted_content, 'ClickHouse');
SELECT count() FROM minicrawl WHERE hasAllTokens(text, 'privacy policy');
```

`hasToken` and `hasAllTokens` / `hasAnyTokens` with a string argument are lowercased for you. With an array
argument they are not: write `hasAnyTokens(text, ['clickhouse', 'duckdb'])` in lowercase, or it matches nothing.

Values of 100 MB and more are indexed by their first 100 MB only, and in those only ASCII letters are
folded, so `hasToken(text, 'Привет')` does not find `ПРИВЕТ` there. These are a few thousand pages, most
of them from sites serving blobs of up to 2.4 GB as their front page: too large for `lowerUTF8`, and
indexing one whole took more memory than the writer has. So a token past the first 100 MB of such a
page is not found by an indexed search; `SETTINGS use_skip_indexes = 0` scans everything instead.

## Queries by day

The table is ordered by `(domain, date)`, which suits the history of one site. The projection `by_date` holds
the same rows ordered by `(date, domain)`, with every column except `text`, `converted_content` and
`tags_attributes`, and ClickHouse picks it by itself for a query over one day or a range of days:

```sql
SELECT server, count() FROM minicrawl WHERE date = '2026-11-21' AND success GROUP BY server ORDER BY count() DESC;
```

A query that names any of those three columns, `SELECT *` included, reads the main order instead, so list
the columns you need.

## Example queries

See [`queries/`](queries/): web server and CMS market share, HTTPS/HSTS adoption, third-party scripts, certificate issuers, full-text search.
