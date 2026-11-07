# Is every dataset the whole dataset?

The rule, set 2026-11-07: **load what the source publishes, all of it.** A partial dataset is
worse than an absent one, because every count taken from it is wrong in a way that does not
announce itself — nothing in `SELECT count() FROM edgar_logs` said it was 2.4% of the record.

Narrowing belongs behind an environment variable for smoke tests, never in a default. Size
and politeness are reasons to make a load slow, resumable and background; they are not
reasons to make it partial.

This is the audit that followed, measured 2026-11-07.

## Fixed

| Dataset | Was | Now |
|---|---|---|
| `edgar_logs` | 91 days of 2017 — the populate defaulted to "the last complete quarter" | the whole archive, 2003-02-14 to 2017-06-30, ~5,200 days and ~100 billion requests. Loading. |
| `goes_glm` | `GLM_FROM` defaulted to 2024-01-01 | 2018-02-13, which is day 044 of 2018 and the first GLM granule NOAA published |

## Still partial

**`crossref`** — 43,401,805 works against a corpus of roughly 165 million. The populate has
two paths: the complete public data file (`CROSSREF_DATA_FILE`, every shard) and a REST API
fallback that fetches a date range, defaulting to works published in 2024. What is loaded
came from the fallback. The fix is the data file, not a wider date range, and it is a
separate job rather than a one-line default change.

## Defined but never loaded

These have table definitions and a populate and no rows. Each needs a run, not a fix:

`ais`, `adsb`, `energy_charts`, `caida`, and the rest of the list in the
`defined-is-not-loaded` note — check with

```sql
SELECT name FROM system.tables
WHERE database = 'datasets' AND engine LIKE '%MergeTree%' AND coalesce(total_rows, 0) = 0
ORDER BY name
```

## Deliberately partial, and documented as such

Dropping a column or a sub-collection is a different decision from loading some of the rows,
and each of these says so in its own README:

- `chronicling_america` — the ALTO XML is not loaded. It is 97% of the download and is word
  coordinates for page images the archive does not publish.
- `courtlistener` — `html_with_citations` is not loaded. It duplicates whichever of the seven
  text columns is set.
- `cia_readingroom` — the OCR is behind `CIA_TEXT=1`, because it is a million separate HTTP
  requests. The catalogue is complete.
- `govinfo` — BILLSTATUS only; the full text of bills is a different collection.
- `nara` — the catalogue, not the scans. The scans are not in the bucket.
- `peeringdb` — the `poc` table is deliberately never loaded: it is personal contact details.
- `fcc_amateur` — no names and no street addresses.

## Cannot be loaded, and why

See `docs/government-archive-candidates.md` for the full reasoning on NASA NTRS, UK National
Archives Discovery, DTIC, EUR-Lex and USAspending. The short version is that a source with no
bulk route, where the only option is tens of thousands of requests to a public search API, is
one this collection leaves alone.
