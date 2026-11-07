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

**`chronicling_america`** — 1,236 of the archive's 3,064 batches, 9.5 million pages of
roughly 20 million. Not a design decision: 19 hours and 1.1 TB in, the whole of
`chroniclingamerica.loc.gov/data/` began answering `HTTP 429` with `cf-mitigated: challenge`,
which is Cloudflare bot protection rather than a rate limit — no `Retry-After` to honour and
no number of retries that gets through. The host's other paths now 308 to `www.loc.gov`;
`/data/` is still the live bulk route, so this is a block to wait out, not a move to follow.

The loader made it worse by not noticing. Every remaining batch spent its five retries and
failed, and the run walked the rest of the queue the same way: 1,325 refused requests, and a
transient block that would have ended as a cheerful "done" with 60% of the archive missing.
Fixed on 2026-11-07 — the first 429 raises a marker, every other worker exits without a
request, and the parent turns it into a failed run with the count it reached.

**`govinfo`** — one of the fifteen bulk collections govinfo publishes. BILLSTATUS is the
metadata of every bill since 2003; the fourteen others are not variations on it. `BILLS` is
the full text of every bill of the 111th Congress onward, `STATUTE` is 139 volumes of the
Statutes at Large reaching back to 1789, `FR` is the Federal Register from 1994 and `CFR`
the Code of Federal Regulations from 1996, `PLAW` the public laws, `COMPS` 2,724 compiled
statutes, `ECFR` 50 titles. All of them answer the same JSON bulk index anonymously, so the
reason only one is loaded is that only one was written, not that the rest are unavailable.
This is the largest clearly-fixable gap in the government set.

**`hansard`** — 18,097 sitting days of the 40,838 the nine series offer. Commons is complete
(16,066 days, 1919-02-04 to 2026-11-04); the Lords is part-loaded and Westminster Hall,
Holyrood, Stormont and the four written-answer and written-statement series have not started.
This one is simply still running, and at the ~2,000 days an hour it reached it needs about
eleven more. The same burn-the-queue flaw was fixed here too, with a threshold rather than a
single failure: mySociety 503s one request at a time under load, so the run gives up after 50
consecutive failures and not before.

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
- `nara` — the catalogue, not the scans. The scans are not in the bucket.
- `peeringdb` — the `poc` table is deliberately never loaded: it is personal contact details.
- `fcc_amateur` — no names and no street addresses.

## Cannot be loaded, and why

See `docs/government-archive-candidates.md` for the full reasoning on NASA NTRS, UK National
Archives Discovery, DTIC, EUR-Lex and USAspending. The short version is that a source with no
bulk route, where the only option is tens of thousands of requests to a public search API, is
one this collection leaves alone.
